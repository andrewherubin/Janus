extends "res://tests/framework/test_case.gd"

## Grounding, overlay/road conformance, water seating, rural density clearance
## and world-budget regression checks for the 2 km map polish pass.

const MissionScript = preload("res://game/src/ui/mission.gd")
const TerrainHeightScript = preload("res://game/src/rules/terrain_height.gd")


func _content() -> ContentService:
	return ContentService.new()


func _mission_world(mission_id: String) -> Variant:
	var content := _content()
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission(mission_id)
	mission._build_world()
	return mission


func _surface_y_from_grid(vertices: PackedVector3Array, steps: int, half: float, cell: float, x: float, z: float) -> float:
	var fx := (x + half) / cell
	var fz := (z + half) / cell
	var ix := clampi(int(floor(fx)), 0, steps - 1)
	var iz := clampi(int(floor(fz)), 0, steps - 1)
	var u := clampf(fx - float(ix), 0.0, 1.0)
	var v := clampf(fz - float(iz), 0.0, 1.0)
	var row := steps + 1
	var h00 := vertices[iz * row + ix].y
	var h10 := vertices[iz * row + ix + 1].y
	var h01 := vertices[(iz + 1) * row + ix].y
	var h11 := vertices[(iz + 1) * row + ix + 1].y
	if u + v <= 1.0:
		return h00 + u * (h10 - h00) + v * (h01 - h00)
	return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


func test_terrain_height_matches_rendered_mesh_triangles_at_sample_points() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	var terrain: TerrainHeight = mission._ensure_terrain()
	var playable := mission.get_node_or_null("PlayableTerrain") as MeshInstance3D
	assert_is_not_null(playable)
	if playable == null:
		mission.free()
		return
	var arrays := playable.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var steps := 128
	assert_eq(vertices.size(), (steps + 1) * (steps + 1), "heightfield mesh should keep the 16 m grid vertex layout")
	for point in [
		Vector2(0.0, 0.0), Vector2(-560.0, 520.0), Vector2(-560.0, -540.0), Vector2(550.0, -530.0),
		Vector2(560.0, 540.0), Vector2(401.5, 628.5), Vector2(-1010.5, 759.5), Vector2(777.3, 311.8),
		Vector2(-250.4, -120.7), Vector2(270.2, 180.4), Vector2(1023.5, -512.5), Vector2(-900.25, 600.75),
	]:
		var p: Vector2 = point
		var expected := _surface_y_from_grid(vertices, steps, MissionScript.MAP_HALF_EXTENT, terrain.cell_size, p.x, p.y)
		assert_in_delta(terrain.height_at(p.x, p.y), expected, 0.001, "runtime height should exactly sample the rendered terrain triangles at %s" % str(p))
	# Pond basin must stay carved under the rendered mesh rather than raised by the nearby farm pad.
	var pond: Dictionary = mission._ensure_layout().get("pond", {})
	var pond_center: Vector3 = pond.get("center", Vector3.ZERO)
	var pond_radii: Vector2 = pond.get("radii", Vector2(10.0, 10.0))
	var water_level := terrain.pond_water_level()
	for frac in [0.55, 0.7, 0.82]:
		for step in range(8):
			var angle := TAU * float(step) / 8.0
			var px := pond_center.x + cos(angle) * pond_radii.x * float(frac)
			var pz := pond_center.z + sin(angle) * pond_radii.y * float(frac)
			assert_true(terrain.height_at(px, pz) < water_level - 0.2, "pond basin interior should remain below water level")
	# Pond surface mesh feathers to zero alpha at the bank and is opaque in the basin.
	var pond_node := mission.get_node_or_null("WaterFeature/PondWater") as MeshInstance3D
	assert_is_not_null(pond_node)
	if pond_node != null:
		var parr := pond_node.mesh.surface_get_arrays(0)
		var colors: PackedColorArray = parr[Mesh.ARRAY_COLOR]
		assert_greater(colors.size(), 200)
		var min_a := 2.0
		var max_a := -1.0
		for c in colors:
			min_a = minf(min_a, c.a)
			max_a = maxf(max_a, c.a)
		assert_less(min_a, 0.05, "pond shoreline should fade to transparent")
		assert_greater(max_a, 0.95, "pond center should be fully opaque surface")
		var pmat := pond_node.material_override as ShaderMaterial
		assert_eq(pmat.shader.resource_path, MissionScript.WATER_SHADER_PATH)
		assert_true(pmat.shader.code.contains("v_alpha"), "water shader should respect vertex alpha feathering")
	mission.free()


func test_road_network_is_merged_conforming_and_hub_junction_covers_overlap() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	var terrain: TerrainHeight = mission._ensure_terrain()
	var layout: Dictionary = mission._ensure_layout()
	var road_root := mission.get_node_or_null("RoadNetwork") as Node3D
	assert_is_not_null(road_root)
	if road_root == null:
		mission.free()
		return
	assert_less_equal(road_root.get_child_count(), 3, "roads should be merged into base/rut/puddle meshes")
	var surfaces := road_root.get_node_or_null("RoadSurfaces") as MeshInstance3D
	var ruts := road_root.get_node_or_null("RoadRuts") as MeshInstance3D
	assert_is_not_null(surfaces)
	assert_is_not_null(ruts)
	if surfaces != null:
		var smat := surfaces.material_override as ShaderMaterial
		assert_eq(smat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
		var arr := surfaces.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		assert_greater(verts.size(), 5000, "road network should be subdivided for terrain conformance")
		var max_edge := 0.0
		var hub_covered := false
		var hub: Vector3 = (layout.get("crossroads", {}) as Dictionary).get("center", Vector3.ZERO)
		for v in verts:
			assert_in_delta(v.y, terrain.height_at(v.x, v.z) + MissionScript.ROAD_BASE_OFFSET, 0.01, "road surface vertex should follow terrain mesh height")
			assert_true(v.y > terrain.height_at(v.x, v.z), "road surface should sit above terrain")
			if Vector2(v.x - hub.x, v.z - hub.z).length() < 0.3:
				hub_covered = true
		assert_true(hub_covered, "central star junction should carry a conforming junction cap")
		var alpha_min := 2.0
		for c in colors:
			alpha_min = minf(alpha_min, c.a)
		assert_less(alpha_min, 0.05, "road shoulders should feather to transparent")
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var a := verts[idx[t]]
			var b := verts[idx[t + 1]]
			var c := verts[idx[t + 2]]
			max_edge = maxf(max_edge, maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))))
		assert_less(max_edge, 40.0, "road triangles should not span across the map")
	if ruts != null:
		var rmat := ruts.material_override as ShaderMaterial
		assert_eq(rmat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
		var rarr := ruts.mesh.surface_get_arrays(0)
		var rverts: PackedVector3Array = rarr[Mesh.ARRAY_VERTEX]
		assert_greater(rverts.size(), 1000)
		for v in rverts:
			assert_in_delta(v.y, terrain.height_at(v.x, v.z) + MissionScript.ROAD_RUT_OFFSET, 0.01, "rut ribbon should follow terrain mesh height")
	var puddles := road_root.get_node_or_null("RoadPuddles") as MeshInstance3D
	if puddles != null:
		var parr := puddles.mesh.surface_get_arrays(0)
		var pverts: PackedVector3Array = parr[Mesh.ARRAY_VERTEX]
		assert_less_equal(int(round(float(pverts.size()) / 25.0)), MissionScript.MAX_ROAD_PUDDLES, "road puddles should stay capped")
	mission.free()


func test_ground_overlay_meshes_feather_and_conform_to_terrain() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	var terrain: TerrainHeight = mission._ensure_terrain()
	var rect_mesh: ArrayMesh = mission._conform_rect_mesh(Vector3(120.0, 0.0, -80.0), Vector2(80.0, 50.0), 18.0, 0.02, 5.0)
	var rect_arr := rect_mesh.surface_get_arrays(0)
	var rect_verts: PackedVector3Array = rect_arr[Mesh.ARRAY_VERTEX]
	var rect_cols: PackedColorArray = rect_arr[Mesh.ARRAY_COLOR]
	assert_greater(rect_verts.size(), 100)
	var rect_min_alpha := 2.0
	var rect_max_alpha := -1.0
	for i in range(rect_verts.size()):
		var v := rect_verts[i]
		assert_in_delta(v.y, terrain.height_at(120.0 + v.x, -80.0 + v.z) + 0.02, 0.01)
		rect_min_alpha = minf(rect_min_alpha, rect_cols[i].a)
		rect_max_alpha = maxf(rect_max_alpha, rect_cols[i].a)
	assert_less(rect_min_alpha, 0.05, "rect field/mud overlays should feather to transparent edges")
	assert_greater(rect_max_alpha, 0.95, "rect patches should keep a solid interior")
	var ell_mesh: ArrayMesh = mission._conform_ellipse_mesh(Vector3(160.0, 0.0, 650.0), Vector2(80.0, 42.0), 12.0, 0.021, 20, 2)
	var ell_arr := ell_mesh.surface_get_arrays(0)
	var ell_verts: PackedVector3Array = ell_arr[Mesh.ARRAY_VERTEX]
	var ell_cols: PackedColorArray = ell_arr[Mesh.ARRAY_COLOR]
	assert_greater(ell_verts.size(), 150, "large mud ellipses should be smooth instead of 20-gons")
	var ell_min_alpha := 2.0
	var ell_max_alpha := -1.0
	for i in range(ell_verts.size()):
		var v := ell_verts[i]
		assert_in_delta(v.y, terrain.height_at(160.0 + v.x, 650.0 + v.z) + 0.021, 0.01)
		ell_min_alpha = minf(ell_min_alpha, ell_cols[i].a)
		ell_max_alpha = maxf(ell_max_alpha, ell_cols[i].a)
	assert_less(ell_min_alpha, 0.05)
	assert_greater(ell_max_alpha, 0.95)
	for kind in ["ground_grass", "ground_mud", "ground_dirt", "ground_road", "ground_gravel", "ground_cobble"]:
		var mat := mission._ground_patch_material(str(kind), Color(0.42, 0.37, 0.28, 1.0)) as ShaderMaterial
		assert_is_not_null(mat)
		if mat != null:
			assert_eq(mat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
			assert_true(mat.shader.code.contains("ALPHA"))
			assert_true(mat.render_priority < 0, "ground overlays should render beneath water")
	var water_mat := mission._water_material(Color(0.20, 0.23, 0.20, 1.0)) as ShaderMaterial
	assert_is_not_null(water_mat)
	if water_mat != null:
		assert_true(water_mat.render_priority > 0, "water should render above submerged ground overlays")
	mission.free()


func _check_rural_layer(mission: Variant, layout: Dictionary, terrain: TerrainHeight, node_name: String, max_cap: int) -> int:
	var mmi := mission.get_node_or_null(node_name) as MultiMeshInstance3D
	assert_is_not_null(mmi, "%s should have a MultiMesh instance" % node_name)
	var transforms: Array = mission._rural_layer_transforms.get(node_name, [])
	var count := transforms.size()
	assert_greater(count, 0, "%s should contain deterministic rural detail" % node_name)
	assert_less_equal(count, max_cap, "%s should stay within its instance cap" % node_name)
	if mmi != null:
		assert_eq(mmi.multimesh.instance_count, count, "%s MultiMesh should match its generated transforms" % node_name)
	var half := float(layout.get("half_extent", MissionScript.MAP_HALF_EXTENT))
	for raw_xf in transforms:
		var xf: Transform3D = raw_xf
		var origin: Vector3 = xf.origin
		assert_less(absf(origin.x), half - 8.0)
		assert_less(absf(origin.z), half - 8.0)
		assert_in_delta(origin.y, terrain.height_at(origin.x, origin.z) + 0.0, 0.12, "%s instance should be grounded" % node_name)
		assert_false(mission._inside_pond(origin.x, origin.z, 0.4, layout), "%s should stay out of the pond" % node_name)
		assert_greater(mission._creek_distance(origin.x, origin.z, layout), 1.8, "%s should clear the creek" % node_name)
		assert_greater_equal(mission._road_clearance(origin, layout), 1.0, "%s should clear roads" % node_name)
		assert_false(mission._point_blocked_by_zones(origin, mission._base_avoid_zones(layout)), "%s should clear key gameplay anchors" % node_name)
	return count


func test_rural_density_layers_are_grounded_clear_and_deterministic() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	var terrain: TerrainHeight = mission._ensure_terrain()
	var total_bocage := _check_rural_layer(mission, layout, terrain, "RuralBocage", MissionScript.MAX_RURAL_BOCAGE)
	var total_trees := _check_rural_layer(mission, layout, terrain, "RuralTreeLines", MissionScript.MAX_RURAL_TREELINES)
	var total_orchards := _check_rural_layer(mission, layout, terrain, "RuralOrchards", MissionScript.MAX_RURAL_ORCHARD_BUSHES)
	var total_walls := _check_rural_layer(mission, layout, terrain, "RuralStoneWalls", MissionScript.MAX_RURAL_STONE_WALLS)
	var total_fences := _check_rural_layer(mission, layout, terrain, "RuralFences", MissionScript.MAX_RURAL_FENCES)
	var total_poles := _check_rural_layer(mission, layout, terrain, "RuralTelegraphPoles", MissionScript.MAX_RURAL_TELEGRAPH_POLES)
	assert_greater_equal(total_bocage + total_trees + total_orchards + total_walls + total_fences + total_poles, 320, "rural gaps should carry authored detail layers")
	var static_zones: Array = mission._existing_static_obstacle_zones(layout, true)
	var static_grid: Dictionary = mission._rural_zone_grid(static_zones)
	for node_name in ["RuralBocage", "RuralTreeLines", "RuralOrchards", "RuralStoneWalls", "RuralFences", "RuralTelegraphPoles"]:
		var transforms: Array = mission._rural_layer_transforms.get(node_name, [])
		for raw_xf in transforms:
			var xf: Transform3D = raw_xf
			var origin: Vector3 = xf.origin
			assert_false(mission._rural_point_blocked(origin.x, origin.z, 0.0, static_grid), "%s should not overlap buildings or solid props" % node_name)
	assert_greater_equal(mission._env_scatter_colliders.size(), 650, "rural fill should raise solid scatter density")
	assert_less_equal(mission._env_scatter_colliders.size(), 720, "solid scatter budget should stay bounded")
	var total_mm := 0
	for child in mission.get_children():
		if child is MultiMeshInstance3D:
			total_mm += (child as MultiMeshInstance3D).multimesh.instance_count
	assert_less_equal(total_mm, 9000, "total MultiMesh budget should remain <= 9000 for the 2 km map")
	var statics := 0
	for child in mission.get_children():
		if child is StaticBody3D:
			statics += 1
	assert_less_equal(statics + mission.get_child_count(), 3000, "world graph budget should stay <= 3000")
	var first_bocage: Vector3 = (mission._rural_layer_transforms["RuralBocage"] as Array)[0].origin
	var first_pole: Vector3 = (mission._rural_layer_transforms["RuralTelegraphPoles"] as Array)[0].origin
	mission.free()
	var second: Variant = _mission_world("wwii_patrol")
	var second_bocage: Vector3 = (second._rural_layer_transforms["RuralBocage"] as Array)[0].origin
	var second_pole: Vector3 = (second._rural_layer_transforms["RuralTelegraphPoles"] as Array)[0].origin
	assert_true(first_bocage.distance_to(second_bocage) < 0.001, "rural detail placement should be deterministic")
	assert_true(first_pole.distance_to(second_pole) < 0.001, "rural detail placement should be deterministic")
	second.free()


func test_supply_depot_active_world_stays_within_multimesh_budget_with_rail_sleepers() -> void:
	var mission: Variant = _mission_world("wwii_supply_raid")
	var total_mm := 0
	for child in mission.get_children():
		if child is MultiMeshInstance3D:
			total_mm += (child as MultiMeshInstance3D).multimesh.instance_count
	assert_is_not_null(mission.get_node_or_null("RailSleepers"), "depot rail sleepers should exist")
	assert_less_equal(total_mm, 9000, "active rail depot world should stay within the 2 km MultiMesh budget")
	var statics := 0
	for child in mission.get_children():
		if child is StaticBody3D:
			statics += 1
	assert_less_equal(statics + mission.get_child_count(), 3000, "active depot world graph should stay bounded")
	mission.free()
