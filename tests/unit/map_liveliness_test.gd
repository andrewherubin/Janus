extends "res://tests/framework/test_case.gd"

## Authored map-liveliness coverage: landmark data/rules, merged cluster
## builders, grounding/clearance/determinism, budgets and view-gated ambient
## visual life (patrols, sentries, flags, smoke, lights, birds).

const MissionScript = preload("res://game/src/ui/mission.gd")
const RulesScript = preload("res://game/src/rules/map_liveliness_rules.gd")
const BuilderScript = preload("res://game/src/ui/map_liveliness_builder.gd")
const MissionLayoutScript = preload("res://game/src/rules/mission_layout.gd")

const MISSION_IDS: Array[String] = [
	"wwii_patrol", "wwii_strongpoint", "wwii_supply_raid", "wwii_woodland_ambush",
]


func _content() -> ContentService:
	return ContentService.new()


func _mission_world(mission_id: String) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._mission_def = _content().get_mission(mission_id)
	mission._build_world()
	return mission


func _mesh_triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var tris := 0
	for surf in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surf)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array:
			tris += (indices as PackedInt32Array).size() / 3
	return tris


func _descendant_particle_total(node: Node) -> int:
	var total := 0
	if node is CPUParticles3D:
		total += int((node as CPUParticles3D).amount)
	for child in node.get_children():
		total += _descendant_particle_total(child)
	return total


func _descendant_physics_body_count(node: Node) -> int:
	var count := 0
	if node is PhysicsBody3D or node is Area3D:
		count += 1
	for child in node.get_children():
		count += _descendant_physics_body_count(child)
	return count


func test_authored_landmarks_cover_routes_hamlets_and_poi_outskirts() -> void:
	var content := _content()
	var map_def := content.get_map("wwii_shared_front")
	var landmarks: Array = map_def.get("landmarks", [])
	assert_greater_equal(landmarks.size(), 48, "map should carry authored landmark clusters")
	assert_less_equal(landmarks.size(), RulesScript.MAX_LANDMARKS, "authored landmarks should stay within cap")
	var ids: Dictionary = {}
	var kinds: Dictionary = {}
	var centers: Array[Vector3] = []
	for raw_landmark in landmarks:
		var landmark: Dictionary = raw_landmark
		var id := str(landmark.get("id", ""))
		var kind := str(landmark.get("kind", ""))
		assert_true(id != "", "landmark needs an id")
		assert_false(ids.has(id), "landmark ids should be unique: %s" % id)
		ids[id] = true
		assert_true(RulesScript.kind_is_valid(kind), "landmark kind should be known: %s" % kind)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		var center_pair: Array = landmark.get("center", [])
		assert_eq(center_pair.size(), 2, "landmark center should be [x, z]")
		centers.append(Vector3(float(center_pair[0]), 0.0, float(center_pair[1])))
	for kind in RulesScript.LANDMARK_KINDS:
		assert_greater(int(kinds.get(kind, 0)), 0, "authored story kind should be represented: %s" % kind)
	for site_id in ["village_outskirts", "hill_strongpoint", "supply_depot", "woodland_bridge"]:
		var site: Dictionary = (map_def.get("sites", {}) as Dictionary).get(site_id, {})
		var site_center_pair: Array = site.get("center", [0.0, 0.0])
		var site_center := Vector3(float(site_center_pair[0]), 0.0, float(site_center_pair[1]))
		var nearby := 0
		for c in centers:
			if Vector2(c.x - site_center.x, c.z - site_center.z).length() <= 280.0:
				nearby += 1
		assert_greater_equal(nearby, 2, "%s should have authored outskirt/route clusters nearby" % site_id)
	for raw_hamlet in map_def.get("hamlets", []):
		var hamlet: Dictionary = raw_hamlet
		var hc_pair: Array = hamlet.get("center", [0.0, 0.0])
		var hc := Vector3(float(hc_pair[0]), 0.0, float(hc_pair[1]))
		var hamlet_near := 0
		for c in centers:
			if Vector2(c.x - hc.x, c.z - hc.z).length() <= 45.0:
				hamlet_near += 1
		assert_greater_equal(hamlet_near, 1, "hamlet %s should have an authored farm/gate cluster" % str(hamlet.get("id", "")))
	var roads_by_id: Dictionary = {}
	for raw_road in map_def.get("roads", []):
		var road: Dictionary = raw_road
		roads_by_id[str(road.get("id", ""))] = road
	for road_id in ["hub_village_approach", "village_country_road", "hub_hill_approach", "hill_country_road", "hub_depot_approach", "depot_country_road", "hub_farm_approach", "farm_country_road"]:
		var road_def: Dictionary = roads_by_id.get(road_id, {})
		var a: Array = road_def.get("from", [0.0, 0.0])
		var b: Array = road_def.get("to", [0.0, 0.0])
		var mid := Vector2((float(a[0]) + float(b[0])) * 0.5, (float(a[1]) + float(b[1])) * 0.5)
		var route_near := false
		for c in centers:
			if Vector2(c.x, c.z).distance_to(mid) <= 60.0:
				route_near = true
				break
		assert_true(route_near, "primary route %s should have authored roadside clusters" % road_id)
	# Resolved layout preserves the same authored landmarks for runtime placement.
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	assert_eq((layout.get("landmarks", []) as Array).size(), landmarks.size())
	assert_eq((layout.get("landmarks", []) as Array).size(), 56)
	mission.free()


func test_pure_patrol_routes_and_pose_helpers_are_bounded_and_deterministic() -> void:
	var content := _content()
	var map_def := content.get_map("wwii_shared_front")
	var mission_def := content.get_mission("wwii_patrol")
	var layout := MissionLayoutScript.from_defs(map_def, "village_outskirts", mission_def, "wwii", "test")
	var routes := RulesScript.patrol_routes(layout)
	assert_eq(routes.size(), RulesScript.MAX_PATROL_ROUTES, "all authored patrol routes should resolve")
	var half := float(layout.get("half_extent", 1024.0))
	for raw_route in routes:
		var route: Dictionary = raw_route
		var a: Vector3 = route.get("a", Vector3.ZERO)
		var b: Vector3 = route.get("b", Vector3.ZERO)
		var length := float(route.get("length", 0.0))
		assert_greater(length, 10.0)
		assert_less_equal(length, 200.0)
		assert_less_equal(absf(a.x), half)
		assert_less_equal(absf(a.z), half)
		assert_less_equal(absf(b.x), half)
		assert_less_equal(absf(b.z), half)
		assert_in_delta(Vector2(a.x - b.x, a.z - b.z).length(), length, 0.05)
		var first := RulesScript.patrol_sample(route, 12.5)
		var second := RulesScript.patrol_sample(route, 12.5)
		assert_true((first.get("pos", Vector3.ZERO) as Vector3).distance_to(second.get("pos", Vector3.ZERO) as Vector3) < 0.0001, "patrol samples should be deterministic")
		var extremes: Array[float] = [0.0, 10.0, 100.0, 10000.0]
		for time_s in extremes:
			var sample := RulesScript.patrol_sample(route, time_s)
			var pos: Vector3 = sample.get("pos", Vector3.ZERO)
			var dist: float = float(sample.get("distance", 0.0))
			assert_true(dist >= -0.001 and dist <= length + 0.001, "patrol distance should stay on the route segment")
			assert_true(absf(pos.x) <= half and absf(pos.z) <= half)
			assert_true(pos.distance_to(a) <= length + 0.05 and pos.distance_to(b) <= length + 0.05)
			assert_true(is_finite(float(sample.get("yaw", 0.0))))
	for item in [
		RulesScript.sentry_pose(1.0, 0.5, 0.2),
		RulesScript.sentry_pose(1.0, 0.5, 0.2),
	]:
		var pose: Dictionary = item
		assert_true(absf(float(pose.get("yaw", 0.0)) - 0.5) <= 0.2001 + 0.0001, "sentry sway should stay bounded")
		assert_true(absf(float(pose.get("bob", 0.0))) <= 0.0061, "sentry bob should stay subtle")
	var flag_a := RulesScript.flag_pose(2.2, 1.0, 0.5)
	var flag_b := RulesScript.flag_pose(2.2, 1.0, 0.5)
	assert_true(absf(float(flag_a.get("yaw", 0.0)) - float(flag_b.get("yaw", 0.0))) < 0.0001, "flag pose should be deterministic")
	assert_true(absf(float(flag_a.get("yaw", 0.0)) - 1.0) <= 0.2501)
	assert_less_equal((flag_a.get("offset", Vector3.ZERO) as Vector3).length(), 0.0501)
	assert_eq(RulesScript.patrol_routes(layout).size(), RulesScript.patrol_routes(layout).size())
	assert_false(RulesScript.kind_is_valid("unknown_kind"))
	assert_in_delta(RulesScript.footprint_for_kind("checkpoint"), 5.2, 0.001)
	assert_in_delta(RulesScript.footprint_for_kind("unknown_kind"), 5.0, 0.001)
	assert_is_null(RulesScript.flag_anchor_for_kind("unknown_kind"))
	assert_is_null(RulesScript.sentry_anchor_for_kind("unknown_kind"))


func test_every_cluster_builder_is_bounded_grounded_and_has_colliders() -> void:
	var mission: Variant = MissionScript.new()
	mission._mission_def = _content().get_mission("wwii_patrol")
	mission._ensure_layout()
	var terrain: TerrainHeight = mission._ensure_terrain()
	assert_is_not_null(terrain)
	if terrain == null:
		mission.free()
		return
	var anchor_y := terrain.height_at(0.0, 0.0)
	for kind in RulesScript.LANDMARK_KINDS:
		var builder = BuilderScript.new()
		builder.setup(terrain, Vector3(0.0, anchor_y, 0.0), 0.4, 1)
		builder.build_kind(str(kind))
		var surfaces: Array = builder.finalize_surfaces()
		assert_greater(surfaces.size(), 0, "%s builder should emit merged surfaces" % str(kind))
		assert_less_equal(surfaces.size(), RulesScript.CLUSTER_MAX_SURFACES, "%s should keep draw-call surfaces bounded" % str(kind))
		var footprint := RulesScript.footprint_for_kind(str(kind))
		var triangles := 0
		for raw_surface in surfaces:
			var surface: Dictionary = raw_surface
			var verts: PackedVector3Array = surface.get("verts", PackedVector3Array())
			var normals: PackedVector3Array = surface.get("normals", PackedVector3Array())
			var uvs: PackedVector2Array = surface.get("uvs", PackedVector2Array())
			var indices: PackedInt32Array = surface.get("indices", PackedInt32Array())
			assert_greater(verts.size(), 0)
			assert_eq(normals.size(), verts.size(), "%s normals should match vertices" % str(kind))
			assert_eq(uvs.size(), verts.size(), "%s uvs should match vertices" % str(kind))
			assert_eq(indices.size() % 3, 0)
			for v in verts:
				assert_true(is_finite(v.x) and is_finite(v.y) and is_finite(v.z), "%s geometry should be finite" % str(kind))
				assert_less_equal(absf(v.x), footprint + 0.25, "%s x geometry should stay inside its authored footprint" % str(kind))
				assert_less_equal(absf(v.z), footprint + 0.25, "%s z geometry should stay inside its authored footprint" % str(kind))
			for idx in indices:
				assert_true(idx >= 0 and idx < verts.size())
			triangles += indices.size() / 3
		assert_greater(triangles, 40, "%s should carry readable geometry" % str(kind))
		assert_less_equal(triangles, 1600, "%s merged cluster should stay lightweight" % str(kind))
		assert_greater_equal(builder.colliders.size(), 1, "%s should expose primitive collision" % str(kind))
		assert_less_equal(builder.colliders.size(), 12, "%s collider count should stay bounded" % str(kind))
		for raw_collider in builder.colliders:
			var collider: Dictionary = raw_collider
			if str(collider.get("shape", "box")) == "cyl":
				assert_greater(float(collider.get("radius", 0.0)), 0.05)
				assert_greater(float(collider.get("height", 0.0)), 0.05)
			else:
				var size: Vector3 = collider.get("size", Vector3.ZERO)
				assert_greater(size.x, 0.05)
				assert_greater(size.y, 0.05)
				assert_greater(size.z, 0.05)
		var meta: Dictionary = builder.meta
		assert_true(meta.has("fires") and meta.has("lights") and meta.has("smokes"))
	mission.free()


func test_liveliness_clusters_are_grounded_clear_and_within_budgets_all_missions() -> void:
	var content := _content()
	var expected_landmarks := (content.get_map("wwii_shared_front").get("landmarks", []) as Array).size()
	var first_mission_signature: Array = []
	for mission_id in MISSION_IDS:
		var mission: Variant = _mission_world(mission_id)
		var layout: Dictionary = mission._ensure_layout()
		var terrain: TerrainHeight = mission._ensure_terrain()
		assert_true(bool(mission._liveliness_ready))
		var root := mission.get_node_or_null("MapLiveliness") as Node3D
		assert_is_not_null(root, "world should expose a MapLiveliness root")
		var clusters: Array = mission._liveliness_clusters
		assert_eq(clusters.size(), expected_landmarks, "%s should place every authored cluster" % mission_id)
		assert_less_equal(clusters.size(), RulesScript.MAX_LANDMARKS)
		var zones: Array = mission._environment_avoid_zones(layout, true, false)
		zones.append_array(mission._layout_key_anchor_zones(layout))
		zones.append_array(mission._existing_static_obstacle_zones(layout, true))
		var seen_ids: Dictionary = {}
		var total_cluster_tris := 0
		var total_cluster_surfaces := 0
		var total_cluster_colliders := 0
		for raw_cluster in clusters:
			var cluster: Dictionary = raw_cluster
			var id := str(cluster.get("id", ""))
			var kind := str(cluster.get("kind", ""))
			assert_true(RulesScript.kind_is_valid(kind))
			assert_false(seen_ids.has(id), "cluster ids should be unique: %s" % id)
			seen_ids[id] = true
			var anchor: Vector3 = cluster.get("anchor", Vector3.ZERO)
			var footprint := float(cluster.get("footprint", 5.0))
			assert_in_delta(anchor.y, terrain.height_at(anchor.x, anchor.z), 0.001, "cluster anchor should be grounded on terrain")
			assert_greater_equal(mission._road_clearance(anchor, layout), footprint + 1.35 - 0.02, "%s %s should clear roads" % [mission_id, id])
			assert_false(mission._inside_pond(anchor.x, anchor.z, footprint + 0.8, layout), "%s %s should clear the pond" % [mission_id, id])
			assert_greater_equal(mission._creek_distance(anchor.x, anchor.z, layout), footprint + 2.4 - 0.02, "%s %s should clear the creek" % [mission_id, id])
			assert_less_equal(terrain.slope_degrees_at(anchor.x, anchor.z, 1.5), 18.0 + 0.01, "%s %s should sit on buildable ground" % [mission_id, id])
			assert_false(mission._placement_blocked(anchor, zones, footprint + 0.3), "%s %s should clear gameplay/static obstacles" % [mission_id, id])
			var body := cluster.get("body") as StaticBody3D
			assert_is_not_null(body, "%s %s should build a colliding body" % [mission_id, id])
			if body != null:
				assert_eq(body.get_parent(), root, "clusters should be nested under MapLiveliness")
				assert_eq(body.collision_layer, 1)
				assert_eq(body.collision_mask, 1)
				assert_in_delta(body.position.y, anchor.y, 0.001)
				assert_in_delta(body.rotation.y, deg_to_rad(float(cluster.get("yaw", 0.0))), 0.001)
				var shapes := 0
				for child in body.get_children():
					if child is CollisionShape3D:
						var shape_node := child as CollisionShape3D
						assert_true(shape_node.shape is BoxShape3D or shape_node.shape is CylinderShape3D, "%s %s colliders should be shared primitives" % [mission_id, id])
						shapes += 1
				assert_eq(shapes, int(cluster.get("collider_count", 0)), "%s %s collider count should match" % [mission_id, id])
			var mesh_inst := cluster.get("mesh") as MeshInstance3D
			assert_is_not_null(mesh_inst, "%s %s should build a merged mesh instance" % [mission_id, id])
			if mesh_inst != null:
				assert_less_equal(mesh_inst.visibility_range_end, RulesScript.CLUSTER_VISIBILITY_RANGE + 0.01)
				assert_is_not_null(mesh_inst.mesh)
				if mesh_inst.mesh != null:
					assert_less_equal(mesh_inst.mesh.get_surface_count(), RulesScript.CLUSTER_MAX_SURFACES)
					assert_eq(int(cluster.get("surface_count", 0)), mesh_inst.mesh.get_surface_count())
					assert_eq(int(cluster.get("triangles", 0)), _mesh_triangle_count(mesh_inst.mesh))
			var patch_node := root.get_node_or_null("ClusterGround_%s" % id) as MeshInstance3D if root != null else null
			assert_is_not_null(patch_node, "%s %s should carry a conforming ground patch" % [mission_id, id])
			assert_less_equal(int(cluster.get("triangles", 0)), 1600)
			total_cluster_tris += int(cluster.get("triangles", 0))
			total_cluster_surfaces += int(cluster.get("surface_count", 0))
			total_cluster_colliders += int(cluster.get("collider_count", 0))
		assert_less_equal(total_cluster_tris, 40000, "merged clusters should keep total geometry light")
		assert_less_equal(total_cluster_surfaces, 600, "merged cluster surfaces/draw calls should stay bounded")
		assert_less_equal(total_cluster_colliders, 360, "merged cluster primitive collider count should stay bounded")
		# Ambient life caps and nesting.
		assert_greater(mission._liveliness_sentries.size(), 0)
		assert_less_equal(mission._liveliness_sentries.size(), RulesScript.MAX_SENTRIES)
		assert_eq(mission._liveliness_patrols.size(), RulesScript.MAX_PATROL_ROUTES)
		assert_less_equal(mission._liveliness_flags.size(), RulesScript.MAX_AMBIENT_FLAGS)
		assert_greater(mission._liveliness_flags.size(), 0)
		assert_less_equal(mission._liveliness_lights.size(), RulesScript.MAX_AMBIENT_FIRE_LIGHTS)
		assert_greater(mission._liveliness_lights.size(), 0)
		assert_less_equal(mission._liveliness_fire_glows.size(), RulesScript.MAX_LIVELINESS_GLOWS)
		assert_less_equal(mission._liveliness_smokes.size(), RulesScript.MAX_AMBIENT_SMOKE_EMITTERS)
		assert_greater(mission._liveliness_smokes.size(), 0)
		assert_less_equal(mission._liveliness_bird_flocks.size(), RulesScript.MAX_BIRD_FLOCKS)
		assert_eq(mission._liveliness_bird_flocks.size(), RulesScript.MAX_BIRD_FLOCKS)
		for item in mission._liveliness_lights:
			var light := (item as Dictionary).get("node") as OmniLight3D
			assert_is_not_null(light)
			if light != null:
				assert_eq(light.get_parent(), root, "liveliness lights should be nested under MapLiveliness")
				assert_false(light.shadow_enabled, "liveliness practical lights should stay shadowless")
		for item in mission._liveliness_smokes:
			var smoke := (item as Dictionary).get("node") as CPUParticles3D
			assert_is_not_null(smoke)
			if smoke != null:
				assert_eq(smoke.get_parent(), root, "liveliness smoke should be nested under MapLiveliness")
				assert_less_equal(smoke.amount, 16)
		for item in mission._liveliness_flags:
			var flag_node := (item as Dictionary).get("node") as Node3D
			assert_is_not_null(flag_node)
			if flag_node != null:
				assert_eq(flag_node.get_parent(), root)
		for item in mission._liveliness_patrols:
			var patrol := item as Dictionary
			var patrol_node := patrol.get("node") as Node3D
			assert_is_not_null(patrol_node)
			if patrol_node != null:
				assert_eq(patrol_node.get_parent(), root)
				assert_eq(_descendant_physics_body_count(patrol_node), 0, "purely visual patrols should not add physics bodies")
		for item in mission._liveliness_sentries:
			var sentry_node := (item as Dictionary).get("node") as Node3D
			assert_is_not_null(sentry_node)
			if sentry_node != null:
				assert_eq(sentry_node.get_parent(), root)
				assert_eq(_descendant_physics_body_count(sentry_node), 0, "purely visual sentries should not add physics bodies")
		# Existing MultiMesh/graph/particle/light budgets must stay intact.
		var total_mm := 0
		var total_mm_tris := 0
		var shadow_mm_tris := 0
		for child in mission.get_children():
			if child is MultiMeshInstance3D:
				var mmi := child as MultiMeshInstance3D
				if mmi.multimesh != null:
					total_mm += mmi.multimesh.instance_count
					var tris := _mesh_triangle_count(mmi.multimesh.mesh) * mmi.multimesh.instance_count
					total_mm_tris += tris
					if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
						shadow_mm_tris += tris
		assert_less_equal(total_mm, 9000, "%s MultiMesh budget" % mission_id)
		assert_less_equal(total_mm_tris, 4000000, "%s MultiMesh triangle budget" % mission_id)
		assert_less_equal(shadow_mm_tris, 250000, "%s MultiMesh shadow triangle budget" % mission_id)
		var direct_statics := 0
		for child in mission.get_children():
			if child is StaticBody3D:
				direct_statics += 1
		assert_less_equal(direct_statics + mission.get_child_count(), 3000, "%s world graph budget" % mission_id)
		assert_less_equal(mission.get_child_count(), 2000, "%s direct child budget" % mission_id)
		assert_greater_equal(mission._env_scatter_colliders.size(), 650)
		assert_less_equal(mission._env_scatter_colliders.size(), 720)
		assert_less_equal(_descendant_particle_total(mission), 1200, "%s total particle budget across nested emitters" % mission_id)
		var direct_fire_lights := 0
		for child in mission.get_children():
			if str(child.name).begins_with("GroundFireLight"):
				direct_fire_lights += 1
		assert_less_equal(direct_fire_lights, 3, "liveliness fires must not add direct GroundFireLight nodes beyond baseline site/camp fires")
		var signature: Array = []
		for raw_cluster in clusters:
			var c: Dictionary = raw_cluster
			signature.append("%s|%s|%.2f|%.2f|%d|%d" % [str(c.get("id", "")), str(c.get("kind", "")), (c.get("anchor", Vector3.ZERO) as Vector3).x, (c.get("anchor", Vector3.ZERO) as Vector3).z, int(c.get("triangles", 0)), int(c.get("surface_count", 0))])
		if first_mission_signature.is_empty():
			first_mission_signature = signature
		else:
			assert_eq(signature, first_mission_signature, "cluster placement should be deterministic across missions")
		mission.free()
	# Determinism across fresh builds of the same mission.
	var first: Variant = _mission_world("wwii_patrol")
	var first_anchors: Array = []
	for raw_cluster in first._liveliness_clusters:
		first_anchors.append(((raw_cluster as Dictionary).get("anchor", Vector3.ZERO) as Vector3))
	var first_ids: Array = []
	for raw_cluster in first._liveliness_clusters:
		first_ids.append(str((raw_cluster as Dictionary).get("id", "")))
	first.free()
	var second: Variant = _mission_world("wwii_patrol")
	var second_anchors: Array = []
	for raw_cluster in second._liveliness_clusters:
		second_anchors.append(((raw_cluster as Dictionary).get("anchor", Vector3.ZERO) as Vector3))
	var second_ids: Array = []
	for raw_cluster in second._liveliness_clusters:
		second_ids.append(str((raw_cluster as Dictionary).get("id", "")))
	assert_eq(second_ids, first_ids, "cluster order should be deterministic")
	assert_eq(second_anchors.size(), first_anchors.size())
	for i in range(first_anchors.size()):
		assert_true((first_anchors[i] as Vector3).distance_to(second_anchors[i] as Vector3) < 0.001, "cluster anchors should be deterministic")
	second.free()


func test_ambient_visual_life_is_view_gated_animated_and_purely_visual() -> void:
	var mission: Variant = _mission_world("wwii_patrol")
	mission._briefing_active = false
	mission._pause_active = false
	mission._leaving = false
	var player := CharacterBody3D.new()
	mission.add_child(player)
	mission._player = player
	# Patrols walk deterministically near the player and freeze/hide when far.
	assert_eq(mission._liveliness_patrols.size(), RulesScript.MAX_PATROL_ROUTES)
	var patrol_item: Dictionary = mission._liveliness_patrols[0]
	var patrol_node := patrol_item.get("node") as Node3D
	var route: Dictionary = patrol_item.get("route", {})
	assert_is_not_null(patrol_node)
	if patrol_node != null:
		var route_mid: Vector3 = ((route.get("a", Vector3.ZERO) as Vector3) + (route.get("b", Vector3.ZERO) as Vector3)) * 0.5
		player.position = route_mid + Vector3(0.0, 1.0, 0.0)
		mission._world_anim_t = 0.0
		mission._update_feedback_fx(0.0)
		assert_true(patrol_node.visible, "nearby patrol should be visible")
		var pos_a := patrol_node.position
		mission._world_anim_t = 3.5
		mission._update_feedback_fx(0.0)
		assert_true(patrol_node.position.distance_to(pos_a) > 1.5, "visible patrol should walk its route")
		assert_true(patrol_node.visible)
		assert_less_equal(patrol_node.get_child_count(), 2, "each patrol should carry two lightweight soldier figures")
		var expected_mid := RulesScript.patrol_sample(route, 3.5)
		assert_in_delta(patrol_node.rotation.y, float(expected_mid.get("yaw", 0.0)), 0.001, "patrol should face along its route")
		var patrol_pos_b := patrol_node.position
		# Far away: patrol should be culled and frozen in place.
		player.position = route_mid + Vector3(0.0, 1.0, 0.0) + Vector3(1600.0, 0.0, 1600.0)
		mission._world_anim_t = 8.0
		mission._update_feedback_fx(0.0)
		assert_false(patrol_node.visible, "distant patrol should be hidden")
		assert_true(patrol_node.position.distance_to(patrol_pos_b) < 0.001, "hidden patrol should not keep simulating")
		# Returning near restores the deterministic absolute-time pose.
		player.position = route_mid + Vector3(0.0, 1.0, 0.0)
		mission._world_anim_t = 8.0
		mission._update_feedback_fx(0.0)
		assert_true(patrol_node.visible, "patrol should restore when approached")
		var expected := RulesScript.patrol_sample(route, 8.0)
		var expected_pos: Vector3 = expected.get("pos", Vector3.ZERO)
		assert_in_delta(patrol_node.position.x, expected_pos.x, 0.05)
		assert_in_delta(patrol_node.position.z, expected_pos.z, 0.05)
		# Ping-pong turnaround flips facing direction deterministically.
		var route_len := float(route.get("length", 100.0))
		var route_speed := float(route.get("speed", 1.15))
		mission._world_anim_t = route_len / route_speed * 1.5
		mission._update_feedback_fx(0.0)
		var expected_back := RulesScript.patrol_sample(route, mission._world_anim_t)
		assert_false(bool(expected_back.get("forward", true)), "patrol should have reversed at the far endpoint")
		assert_in_delta(patrol_node.rotation.y, float(expected_back.get("yaw", 0.0)), 0.001)
	# Sentries sway gently near the player and cull far away.
	assert_greater(mission._liveliness_sentries.size(), 0)
	var sentry_item: Dictionary = mission._liveliness_sentries[0]
	var sentry_node := sentry_item.get("node") as Node3D
	var sentry_pos: Vector3 = sentry_item.get("pos", Vector3.ZERO)
	assert_is_not_null(sentry_node)
	if sentry_node != null:
		player.position = sentry_pos + Vector3(2.0, 0.0, 2.0)
		mission._world_anim_t = 0.0
		mission._update_feedback_fx(0.0)
		assert_true(sentry_node.visible)
		var yaw_0 := sentry_node.rotation.y
		mission._world_anim_t = 2.8
		mission._update_feedback_fx(0.0)
		assert_true(absf(sentry_node.rotation.y - yaw_0) > 0.0005, "sentry should slowly look around")
		var sentry_base := RulesScript.sentry_pose(2.8, float(sentry_item.get("base_yaw", 0.0)), 0.0)
		assert_in_delta(sentry_node.position.y, sentry_pos.y + float(sentry_base.get("bob", 0.0)), 0.02)
		player.position = sentry_pos + Vector3(900.0, 0.0, 900.0)
		mission._update_feedback_fx(0.0)
		assert_false(sentry_node.visible, "distant sentry should be hidden")
	# Flags sway and stay bounded.
	assert_greater(mission._liveliness_flags.size(), 0)
	var flag_item: Dictionary = mission._liveliness_flags[0]
	var flag_node := flag_item.get("node") as Node3D
	var flag_pos: Vector3 = flag_item.get("pos", Vector3.ZERO)
	assert_is_not_null(flag_node)
	if flag_node != null:
		mission._world_anim_t = 0.0
		mission._update_feedback_fx(0.0)
		var flag_yaw_0 := flag_node.rotation.y
		var flag_pos_0 := flag_node.position
		mission._world_anim_t = 0.8
		mission._update_feedback_fx(0.0)
		assert_greater(absf(flag_node.rotation.y - flag_yaw_0), 0.001, "flag cloth should sway")
		assert_less_equal(flag_node.position.distance_to(flag_pos_0), 0.06, "flag sway offset should stay subtle")
		assert_less_equal(flag_node.position.distance_to(flag_pos), 0.06)
	# Birds include added rural flocks and animate their wings.
	assert_eq(mission._liveliness_bird_flocks.size(), RulesScript.MAX_BIRD_FLOCKS)
	var flock := (mission._liveliness_bird_flocks[0] as Dictionary).get("node") as Node3D
	assert_is_not_null(flock)
	if flock != null:
		assert_greater_equal(flock.get_child_count(), 4)
		mission._world_anim_t = 1.3
		mission._update_feedback_fx(0.02)
		var bird := flock.get_child(0) as Node3D
		if bird != null:
			assert_greater(absf(bird.rotation.z), 0.001, "added bird flocks should flap")
	# Practical fire lights are distance-gated; smoke emitters are bounded.
	var light_item: Dictionary = mission._liveliness_lights[0]
	var light := light_item.get("node") as OmniLight3D
	assert_is_not_null(light)
	if light != null:
		var light_pos: Vector3 = light_item.get("pos", Vector3.ZERO)
		player.position = light_pos + Vector3(2.0, 0.0, 2.0)
		mission._update_weather_fx(0.5)
		assert_true(light.visible, "nearby liveliness practical light should be enabled")
		player.position = light_pos + Vector3(900.0, 0.0, 900.0)
		mission._update_weather_fx(0.5)
		assert_false(light.visible, "distant liveliness practical light should be distance-culled")
	assert_greater(mission._liveliness_smokes.size(), 0)
	for item in mission._liveliness_smokes:
		var smoke := (item as Dictionary).get("node") as CPUParticles3D
		assert_is_not_null(smoke)
		if smoke != null:
			assert_less_equal(smoke.amount, 16)
			assert_true(smoke.visibility_range_end <= RulesScript.CLUSTER_VISIBILITY_RANGE + 0.01)
	player.free()
	mission.free()
