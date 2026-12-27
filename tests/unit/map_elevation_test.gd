extends "res://tests/framework/test_case.gd"

## Playable 2 km terrain elevation, grounding, seam, parity and budget checks.

const MissionScript = preload("res://game/src/ui/mission.gd")
const TerrainHeightScript = preload("res://game/src/rules/terrain_height.gd")
const MissionLayoutScript = preload("res://game/src/rules/mission_layout.gd")


func _content() -> ContentService:
	return ContentService.new()


func _layout_for(mission_id: String) -> Dictionary:
	var content := _content()
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission(mission_id)
	var layout: Dictionary = mission._ensure_layout()
	mission.free()
	return layout


func _mission_world(mission_id: String) -> Variant:
	var content := _content()
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission(mission_id)
	mission._build_world()
	return mission


func test_elevation_model_is_deterministic_finite_and_sector_distinct() -> void:
	var layout := _layout_for("wwii_patrol")
	var first: TerrainHeight = TerrainHeightScript.new(layout)
	var second: TerrainHeight = TerrainHeightScript.new(layout)
	assert_true(first.has_elevation, "shared map should load authored elevation")
	assert_false(first._pads.is_empty(), "elevation should create graded site pads")
	var legacy_layout: Dictionary = MissionLayoutScript.fallback_legacy({"id": "legacy", "era": "wwii"}, "wwii", "legacy")
	var legacy: TerrainHeight = TerrainHeightScript.new(legacy_layout)
	assert_false(legacy.has_elevation, "legacy fallback layout should remain flat")
	assert_in_delta(legacy.height_at(12.0, -8.0), 0.0, 0.0001)

	var elev: Dictionary = layout.get("elevation", {})
	var max_grade := float(elev.get("max_grade_degrees", 0.0))
	assert_true(max_grade >= 20.0 and max_grade <= 35.0, "elevation max grade should stay traversable")
	var min_h := 1000000.0
	var max_h := -1000000.0
	for iz in range(-16, 17):
		for ix in range(-16, 17):
			var x := float(ix) * 64.0
			var z := float(iz) * 64.0
			var h := first.height_at(x, z)
			assert_true(is_finite(h), "terrain height must be finite at %f,%f" % [x, z])
			assert_in_delta(second.height_at(x, z), h, 0.0001, "height sampling should be deterministic")
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
	assert_greater(max_h - min_h, 10.0, "playable map should carry real rolling relief")

	var sites: Dictionary = layout.get("sites_by_id", {})
	var village: Vector3 = (sites["village_outskirts"] as Dictionary)["center"]
	var strongpoint: Vector3 = (sites["hill_strongpoint"] as Dictionary)["center"]
	var depot: Vector3 = (sites["supply_depot"] as Dictionary)["center"]
	var woodland: Vector3 = (sites["woodland_bridge"] as Dictionary)["center"]
	var h_village := first.height_at(village.x, village.z)
	var h_strongpoint := first.height_at(strongpoint.x, strongpoint.z)
	var h_depot := first.height_at(depot.x, depot.z)
	var h_woodland := first.height_at(woodland.x, woodland.z)
	assert_greater(h_strongpoint, h_village + 6.0, "hill strongpoint should sit on a real hill")
	assert_greater(h_strongpoint, h_depot + 5.0)
	assert_greater(h_village, h_woodland + 2.0, "village should sit on a slight rise")
	var pond: Dictionary = layout.get("pond", {})
	var pond_center: Vector3 = pond["center"]
	assert_less(first.height_at(pond_center.x, pond_center.z), h_village - 8.0, "pond basin should sit in the lowland")
	assert_less(first.pond_water_level(), first.height_at(village.x, village.z), "water level should follow low terrain")
	assert_greater(first.creek_depth(), 0.5)


func test_site_anchors_routes_and_grid_stay_within_grade_limits() -> void:
	var layout := _layout_for("wwii_patrol")
	var model: TerrainHeight = TerrainHeightScript.new(layout)
	var max_grade := model.max_grade_degrees
	var sites: Array = layout.get("sites", [])
	assert_eq(sites.size(), 4)
	for raw_site in sites:
		var site: Dictionary = raw_site
		var anchors: Array = [site.get("center", Vector3.ZERO), site.get("staging_center", Vector3.ZERO), site.get("extraction", Vector3.ZERO)]
		anchors.append_array(site.get("insertion", []))
		anchors.append_array(site.get("objectives", []))
		anchors.append_array(site.get("enemy_spawns", []))
		anchors.append_array(site.get("reinforcement_spawns", []))
		for raw_pos in anchors:
			var pos: Vector3 = raw_pos
			assert_true(model.pad_flat_coverage(pos.x, pos.z), "site anchor should sit on a graded terrain pad: %s" % str(pos))
			assert_less_equal(model.slope_degrees_at(pos.x, pos.z), max_grade + 0.1, "site anchor grade should stay traversable")
	for raw_road in layout.get("roads", []):
		var road: Dictionary = raw_road
		var a: Vector3 = road["a"]
		var b: Vector3 = road["b"]
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var steps := maxi(2, int(ceil(flat.length() / 16.0)))
		for step in range(steps + 1):
			var t := float(step) / float(steps)
			var px := a.x + (b.x - a.x) * t
			var pz := a.z + (b.z - a.z) * t
			assert_less_equal(model.slope_degrees_at(px, pz), max_grade + 0.5, "road %s should stay graded" % str(road.get("id", "")))
	# Dense 16 m grid traversal check over the full playable 1 km square.
	var worst_grade := 0.0
	for iz in range(-64, 65):
		for ix in range(-64, 65):
			var x := float(ix) * 16.0
			var z := float(iz) * 16.0
			var h := model.height_at(x, z)
			assert_true(is_finite(h))
			var grade := model.slope_degrees_at(x, z, 2.0)
			worst_grade = maxf(worst_grade, grade)
	assert_less_equal(worst_grade, max_grade + 5.0, "playable terrain should remain traversable across the full map")
	assert_greater(worst_grade, 5.0, "playable terrain should carry real slopes")
	var max_h := -1000.0
	var min_h := 1000.0
	for iz in range(-32, 33):
		for ix in range(-32, 33):
			var h2 := model.height_at(ix * 32.0, iz * 32.0)
			max_h = maxf(max_h, h2)
			min_h = minf(min_h, h2)
	assert_greater(max_h - min_h, 15.0, "relief range should be readable across sectors")
	var pond_data: Dictionary = layout.get("pond", {})
	var pond_pos: Vector3 = pond_data.get("center", Vector3.ZERO)
	assert_greater(model.pond_water_level(), model.height_at(pond_pos.x, pond_pos.z), "pond water should sit above the carved basin floor")


func test_terrain_height_parity_fixture_matches_python_reference() -> void:
	var path := "res://game/tests/parity/terrain_height_cases.json"
	assert_true(FileAccess.file_exists(path), "missing terrain parity fixture")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary)
	var data: Dictionary = parsed
	var tolerance := float(data.get("tolerance", 0.002))
	var cases: Array = data.get("cases", [])
	assert_greater_equal(cases.size(), 15, "terrain parity fixture should cover sectors, water, roads and edges")
	var layout := _layout_for("wwii_patrol")
	var model: TerrainHeight = TerrainHeightScript.new(layout)
	for raw_case in cases:
		var item: Dictionary = raw_case
		var x := float(item["x"])
		var z := float(item["z"])
		var expected := float(item["height"])
		assert_in_delta(model.height_at(x, z), expected, tolerance, "terrain parity mismatch at %f,%f" % [x, z])


func test_playable_terrain_mesh_collision_and_outer_seam() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	assert_is_not_null(mission._terrain)
	var terrain: TerrainHeight = mission._ensure_terrain()
	var playable := mission.get_node_or_null("PlayableTerrain") as MeshInstance3D
	assert_is_not_null(playable, "playable heightfield mesh should exist")
	if playable != null:
		assert_true(playable.mesh is ArrayMesh)
		if playable.mesh != null:
			var aabb := playable.mesh.get_aabb()
			assert_in_delta(aabb.size.x, 2048.0, 0.5)
			assert_in_delta(aabb.size.z, 2048.0, 0.5)
			assert_greater(aabb.position.y, -10.0)
			assert_greater(aabb.size.y, 12.0, "playable terrain mesh should carry the sector relief")
		assert_true(playable.material_override is ShaderMaterial)
		if playable.material_override is ShaderMaterial:
			var tmat := playable.material_override as ShaderMaterial
			assert_eq(tmat.shader.resource_path, MissionScript.TERRAIN_SHADER_PATH)
			assert_greater_equal(float(tmat.get_shader_parameter("has_textures")), 0.5)
			assert_greater_equal(float(tmat.get_shader_parameter("has_normals")), 0.5)
	var body := mission.get_node_or_null("PlayableTerrainBody") as StaticBody3D
	assert_is_not_null(body, "playable terrain should have trimesh collision")
	if body != null:
		var col := body.get_child(0) as CollisionShape3D
		assert_is_not_null(col)
		if col != null:
			assert_true(col.shape is ConcavePolygonShape3D)
			if col.shape is ConcavePolygonShape3D:
				var face_count := (col.shape as ConcavePolygonShape3D).get_faces().size() / 3
				assert_greater_equal(face_count, 30000, "trimesh collision should cover the full 2 km heightfield")
				assert_less_equal(face_count, 200000, "collision mesh should stay within a sane budget")
	var outer := mission.get_node_or_null("OuterTerrain") as MeshInstance3D
	assert_is_not_null(outer)
	if outer != null and outer.mesh != null:
		var oaabb := outer.mesh.get_aabb()
		assert_greater_equal(oaabb.size.x, 3000.0)
		assert_greater_equal(oaabb.size.z, 3000.0)
	for edge_point in [
		Vector2(1024.0, 0.0), Vector2(-1024.0, 0.0), Vector2(0.0, 1024.0), Vector2(0.0, -1024.0),
		Vector2(1024.0, 1024.0), Vector2(-1024.0, 620.0), Vector2(480.0, -1024.0), Vector2(-1024.0, -1024.0),
	]:
		assert_in_delta(mission._outer_terrain_height(edge_point.x, edge_point.y), terrain.height_at(edge_point.x, edge_point.y), 0.0001, "outer terrain must meet playable edge at %s" % str(edge_point))
		assert_less_equal(mission._outer_terrain_height(edge_point.x * 0.9, edge_point.y * 0.9), terrain.height_at(edge_point.x * 0.9, edge_point.y * 0.9) + 0.001)
	assert_greater(mission._outer_terrain_height(1300.0, 0.0), terrain.height_at(1024.0, 0.0) + 3.0)
	var wall_count := 0
	for child in mission.get_children():
		if child is StaticBody3D and str(child.name).begins_with("BoundaryWall_"):
			wall_count += 1
	assert_eq(wall_count, 32, "boundary wall segments should still enclose +-1024 m")
	mission.free()


func test_mission_gameplay_and_site_props_are_grounded_on_terrain() -> void:
	var content := _content()
	var saved_objectives: Array = []
	for obj in GameState.objectives:
		saved_objectives.append(obj)
	for mission_id in content.get_mission_ids_for_era("wwii"):
		var mission: Variant = MissionScript.new()
		var mission_def := content.get_mission(mission_id)
		mission._mission_def = mission_def
		var layout: Dictionary = mission._ensure_layout()
		mission._build_world()
		mission._build_players()
		GameState.objectives.clear()
		var template: Array = mission_def.get("objective_template", [])
		var descriptions: Array = mission_def.get("objective_descriptions", [])
		var raw_objectives: Array = mission_def.get("objectives", [])
		for i in range(template.size()):
			var raw_obj: Dictionary = raw_objectives[i] if i < raw_objectives.size() else {}
			var desc := str(descriptions[i]) if i < descriptions.size() else str(raw_obj.get("description", ""))
			GameState.objectives.append(ObjectiveData.new("%s_obj_%d" % [mission_id, i + 1], str(template[i]), desc, bool(raw_obj.get("optional", false))))
		mission._build_objectives()
		mission._build_extraction()
		mission._build_enemies()
		var terrain: TerrainHeight = mission._ensure_terrain()
		# Site props and cover bodies should sit on the sampled terrain height.
		var grounded_props := 0
		for child in mission.get_children():
			if not (child is StaticBody3D):
				continue
			var body := child as StaticBody3D
			var shape_node := body.get_child(1) as CollisionShape3D if body.get_child_count() > 1 else null
			if shape_node == null or not (shape_node.shape is BoxShape3D):
				continue
			var box := (shape_node.shape as BoxShape3D).size
			if maxf(box.x, box.z) > 10.0:
				continue
			var expected := terrain.height_at(body.position.x, body.position.z)
			assert_in_delta(body.position.y, expected, 0.02, "prop should be grounded in %s" % mission_id)
			grounded_props += 1
		assert_greater(grounded_props, 15, "site dressing props should be grounded in %s" % mission_id)
		var insertion: Array = layout.get("player_spawns", [])
		assert_false(insertion.is_empty())
		var player_spawn: Vector3 = insertion[0]
		var player := mission._players_by_peer.values()[0] as Node3D
		assert_in_delta(player.position.y, terrain.height_at(player_spawn.x, player_spawn.z) + 1.2, 0.02, "player spawn should sit above terrain")
		var objectives: Array = layout.get("gameplay_objective_positions", [])
		assert_greater_equal(objectives.size(), 4)
		assert_eq(objectives.size(), mission._objective_markers.size())
		assert_eq(objectives.size(), GameState.objectives.size())
		for i in range(objectives.size()):
			var raw_obj: Vector3 = objectives[i]
			var marker: Node3D = mission._objective_markers[i]
			assert_in_delta(marker.position.y, terrain.height_at(raw_obj.x, raw_obj.z) + 0.5, 0.02, "objective marker should stand on terrain")
		var extraction: Vector3 = layout.get("extraction_position", Vector3.ZERO)
		var extraction_marker := mission._extraction_area.get_parent() as Node3D
		assert_in_delta(extraction_marker.position.y, terrain.height_at(extraction.x, extraction.z), 0.02, "extraction marker should sit on terrain")
		var spawns: Array = layout.get("garrison_positions", [])
		assert_greater_equal(spawns.size(), 16)
		assert_eq(mission._enemies.size(), spawns.size())
		for i in range(spawns.size()):
			var raw_enemy: Vector3 = spawns[i]
			var enemy_node := (mission._enemies[i] as Dictionary).get("node") as Node3D
			assert_in_delta(enemy_node.position.y, terrain.height_at(raw_enemy.x, raw_enemy.z) + 1.0, 0.02, "enemy spawn should sit above terrain")
		mission.free()
	GameState.objectives.clear()
	for obj in saved_objectives:
		GameState.objectives.append(obj)


func test_remote_sparse_and_streamed_sites_keep_elevation_grounding() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	var terrain: TerrainHeight = mission._ensure_terrain()
	var hill_site: Dictionary = (layout["sites_by_id"] as Dictionary)["hill_strongpoint"]
	var center: Vector3 = hill_site["center"]
	var remote_root := mission.get_node_or_null("RemoteSite_hill_strongpoint") as Node3D
	assert_is_not_null(remote_root)
	if remote_root != null:
		var grounded_meshes := 0
		for child in remote_root.get_children():
			if child is MeshInstance3D:
				var mesh_node := child as MeshInstance3D
				assert_in_delta(mesh_node.position.y, terrain.height_at(mesh_node.position.x, mesh_node.position.z), 0.02, "sparse landmark should be grounded")
				grounded_meshes += 1
			elif child is Label3D:
				var label := child as Label3D
				assert_greater(label.position.y, terrain.height_at(label.position.x, label.position.z) + 1.0)
		assert_greater_equal(grounded_meshes, 3, "remote sparse site should keep its landmark models")
	var player := CharacterBody3D.new()
	player.position = Vector3(center.x, terrain.height_at(center.x, center.z) + 1.0, center.z)
	mission.add_child(player)
	mission._player = player
	mission._update_world_streaming()
	assert_true(bool(mission._remote_sites_built.get("hill_strongpoint", false)), "approaching remote site should stream its dense dressing")
	var streamed_props := 0
	for child in mission.get_children():
		if child is StaticBody3D:
			var body := child as StaticBody3D
			var shape_node := body.get_child(1) as CollisionShape3D if body.get_child_count() > 1 else null
			if shape_node == null or not (shape_node.shape is BoxShape3D):
				continue
			var box := (shape_node.shape as BoxShape3D).size
			if maxf(box.x, box.z) > 10.0:
				continue
			if Vector2(body.position.x - center.x, body.position.z - center.z).length() <= float(hill_site.get("radius", 200.0)):
				assert_in_delta(body.position.y, terrain.height_at(body.position.x, body.position.z), 0.02, "streamed site prop should be grounded")
				streamed_props += 1
	assert_greater(streamed_props, 10, "streamed sector should build grounded dense dressing")
	mission.free()


func test_terrain_build_is_cached_bounded_and_headless_fast() -> void:
	var start_ms := Time.get_ticks_msec()
	var first: Variant = _mission_world("wwii_patrol")
	var elapsed_ms := Time.get_ticks_msec() - start_ms
	assert_less(elapsed_ms, 10000, "first headless terrain/world build should stay practical")
	var first_playable := first.get_node_or_null("PlayableTerrain") as MeshInstance3D
	var first_outer := first.get_node_or_null("OuterTerrain") as MeshInstance3D
	assert_is_not_null(first_playable)
	assert_is_not_null(first_outer)
	var second: Variant = _mission_world("wwii_supply_raid")
	var second_playable := second.get_node_or_null("PlayableTerrain") as MeshInstance3D
	var second_outer := second.get_node_or_null("OuterTerrain") as MeshInstance3D
	assert_is_not_null(second_playable)
	assert_is_not_null(second_outer)
	if first_playable != null and second_playable != null:
		assert_true(first_playable.mesh == second_playable.mesh, "playable terrain mesh geometry should be cached across missions")
	if first_outer != null and second_outer != null:
		assert_true(first_outer.mesh == second_outer.mesh, "outer terrain mesh geometry should be cached across missions")
	assert_less_equal(first.get_child_count(), 2000, "world graph budget should stay bounded with elevation")
	second.free()
	first.free()
