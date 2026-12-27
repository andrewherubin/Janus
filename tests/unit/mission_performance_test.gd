extends "res://tests/framework/test_case.gd"

## Performance/LOD structural guards: lightweight scatter proxies, visibility
## ranges, site visibility hysteresis, light distance gating, terrain/sky shader
## budgets, enemy throttling and ambient actor spawn budgets.

const MissionScript = preload("res://game/src/ui/mission.gd")
const RuntimeScript = preload("res://game/src/ui/battlefield_runtime.gd")
const WorldAssetLibraryScript = preload("res://game/src/ui/world_asset_library.gd")


func _content() -> ContentService:
	return ContentService.new()


func _mesh_triangles(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var tris := 0
	for surf in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surf)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array:
			tris += (indices as PackedInt32Array).size() / 3
		else:
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if verts is PackedVector3Array:
				tris += (verts as PackedVector3Array).size() / 3
	return tris


func _collect_meshes(root: Node, out: Array) -> void:
	if root is MeshInstance3D:
		out.append(root)
	for child in root.get_children():
		_collect_meshes(child, out)


func _new_mission(mission_id: String = "wwii_patrol") -> Variant:
	var mission: Variant = MissionScript.new()
	mission._mission_def = _content().get_mission(mission_id)
	return mission


func test_scatter_proxies_are_lightweight_and_keep_materials() -> void:
	var ids: Array[String] = [
		"fir_sapling", "fern_02", "nettle_plant", "grass_bermuda_01", "moss_01",
		"shrub_02", "shrub_04", "rock_07", "rock_09", "boulder_01",
		"dead_tree_trunk_02", "dry_branches_medium_01", "old_military_crate",
		"wooden_crate_02", "wine_barrel_01", "ammo_box", "wooden_ladder", "Lantern_01",
	]
	for model_id in ids:
		var proxy: ArrayMesh = WorldAssetLibraryScript.scatter_mesh(model_id)
		assert_is_not_null(proxy, "missing scatter proxy for %s" % model_id)
		if proxy == null:
			continue
		assert_greater_equal(proxy.get_surface_count(), 1)
		assert_less_equal(_mesh_triangles(proxy), 220, "scatter proxy %s must stay low-poly" % model_id)
		var mat := proxy.surface_get_material(0)
		assert_true(mat is StandardMaterial3D, "scatter proxy %s should carry a StandardMaterial3D" % model_id)
		assert_true(WorldAssetLibraryScript.scatter_mesh(model_id) == proxy, "scatter proxies should cache")
	assert_is_null(WorldAssetLibraryScript.scatter_mesh("missing_model_xyz"))
	var base := WorldAssetLibraryScript.model_mesh("fern_02")
	var hedge_proxy := WorldAssetLibraryScript.proxy_mesh_for_base(base, "hedge")
	assert_is_not_null(hedge_proxy)
	if hedge_proxy != null:
		assert_less(_mesh_triangles(hedge_proxy), _mesh_triangles(base), "hedge proxy should be lighter than the source mesh")
	assert_is_null(WorldAssetLibraryScript.proxy_mesh_for_base(null))


func test_world_scatter_visibility_ranges_and_gpu_budget() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._build_world()
	var total_mmi_tris := 0
	var shadow_mmi_tris := 0
	var mmi_seen := 0
	for child in mission.get_children():
		if child is MultiMeshInstance3D:
			var mmi := child as MultiMeshInstance3D
			mmi_seen += 1
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				var tris := _mesh_triangles(mmi.multimesh.mesh) * mmi.multimesh.instance_count
				total_mmi_tris += tris
				if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					shadow_mmi_tris += tris
	assert_greater(mmi_seen, 8)
	assert_less_equal(total_mmi_tris, 4000000, "scatter proxies should keep MultiMesh triangle load bounded")
	assert_less_equal(shadow_mmi_tris, 250000, "only low-poly near scatter should cast shadows")
	for name in ["PerimeterTreeline", "CropRows", "FieldBoundaries", "DistantForest", "PondReeds", "GrassScatter", "RockScatter", "BushScatter"]:
		var mmi := mission.get_node_or_null(str(name)) as MultiMeshInstance3D
		assert_is_not_null(mmi, "missing scatter node %s" % str(name))
		if mmi != null:
			assert_eq(mmi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s should not pay a shadow pass" % str(name))
	var env_trees := mission.get_node_or_null("EnvTrees") as MultiMeshInstance3D
	assert_is_not_null(env_trees)
	if env_trees != null and env_trees.multimesh != null and env_trees.multimesh.mesh != null:
		assert_less_equal(_mesh_triangles(env_trees.multimesh.mesh), 220, "EnvTrees should use the lightweight conifer proxy")
	# Building/prop meshes use visibility ranges so far sectors stop drawing early.
	var ranged_meshes := 0
	var building_meshes: Array = []
	for child in mission.get_children():
		if child is StaticBody3D and str(child.name).begins_with("EnvBuilding_"):
			_collect_meshes(child, building_meshes)
	for raw_mi in building_meshes:
		var mi := raw_mi as MeshInstance3D
		assert_greater(mi.visibility_range_end, 100.0, "building meshes should have a finite visibility range")
		assert_less_equal(mi.visibility_range_end, MissionScript.STRUCTURE_VISIBILITY_RANGE + 0.01)
		ranged_meshes += 1
	assert_greater(ranged_meshes, 40, "enterable building meshes should be visibility-ranged")
	var steady_lights := 0
	for item in mission._flicker_lights:
		if bool(item.get("steady", false)):
			steady_lights += 1
		assert_greater(float(item.get("range", 0.0)), 0.0, "distance-gated lights need a range")
	assert_greater(steady_lights, 2, "interior lights should participate in distance gating")
	mission.free()


func test_site_visibility_hysteresis_hides_nodes_and_colliders() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._build_world()
	var layout: Dictionary = mission._ensure_layout()
	var hill: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("hill_strongpoint", {})
	var center: Vector3 = hill.get("center", Vector3.ZERO)
	var player := CharacterBody3D.new()
	mission.add_child(player)
	mission._player = player
	player.position = center
	mission._update_world_streaming()
	assert_true(bool(mission._remote_sites_built.get("hill_strongpoint", false)))
	assert_true(bool(mission._site_visibility_state.get("hill_strongpoint", false)), "approached site should be visible")
	var nodes: Array = mission._site_visual_nodes.get("hill_strongpoint", [])
	assert_greater(nodes.size(), 20)
	var sample_body: Node3D = player
	for raw_node in nodes:
		if raw_node is StaticBody3D:
			sample_body = raw_node as StaticBody3D
			break
	assert_true(sample_body != player)
	var embedded_shape: CollisionShape3D = null
	for raw_node in nodes:
		if raw_node is StaticBody3D:
			for sub in (raw_node as StaticBody3D).get_children():
				if sub is CollisionShape3D:
					embedded_shape = sub as CollisionShape3D
					break
		if embedded_shape != null:
			break
	assert_is_not_null(embedded_shape)
	if embedded_shape != null:
		assert_false(embedded_shape.disabled)
	var bodies_before := 0
	for child in mission.get_children():
		if child is StaticBody3D:
			bodies_before += 1
	# Far corner: outside the 630 m visible radius and 560 m stream radius of every site.
	player.position = Vector3(0.0, 0.0, -1020.0)
	mission._update_world_streaming()
	assert_false(bool(mission._site_visibility_state.get("hill_strongpoint", true)), "far streamed site should be hidden")
	for raw_node in nodes:
		if raw_node is Node3D:
			assert_false((raw_node as Node3D).visible, "far site child nodes should be hidden")
			break
	if embedded_shape != null:
		assert_true(embedded_shape.disabled, "far site colliders should be disabled")
	# Return within 560 m: nodes re-enable without rebuilding the site.
	player.position = center
	mission._update_world_streaming()
	assert_true(bool(mission._site_visibility_state.get("hill_strongpoint", false)), "returning near the site should re-enable it")
	var bodies_after := 0
	for child in mission.get_children():
		if child is StaticBody3D:
			bodies_after += 1
	assert_eq(bodies_after, bodies_before, "revisited streamed site should not rebuild duplicate bodies")
	if embedded_shape != null:
		assert_false(embedded_shape.disabled, "re-enabled site colliders should restore")
	player.free()
	mission.free()


func test_flicker_lights_distance_gate_and_steady_interior_lights() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._build_world()
	var player := CharacterBody3D.new()
	mission.add_child(player)
	mission._player = player
	var gated: Dictionary = {}
	for item in mission._flicker_lights:
		if bool(item.get("steady", false)):
			continue
		var light := item.get("light") as Light3D
		if light != null and light.get_parent() == mission:
			gated = item
			break
	assert_false(gated.is_empty(), "world should register at least one distance-gated practical light")
	if not gated.is_empty():
		var light := gated.get("light") as Light3D
		var light_pos := light.position
		player.position = Vector3(light_pos.x + 3.0, light_pos.y, light_pos.z + 3.0)
		mission._update_weather_fx(0.5)
		assert_true(light.visible, "nearby practical light should stay enabled")
		player.position = Vector3(light_pos.x + 900.0, light_pos.y, light_pos.z + 900.0)
		mission._update_weather_fx(0.5)
		assert_false(light.visible, "far practical light should be distance-culled")
		var steady := {}
		for item2 in mission._flicker_lights:
			if bool(item2.get("steady", false)):
				steady = item2
				break
		assert_false(steady.is_empty(), "interior light should be tracked as steady")
		if not steady.is_empty():
			var steady_light := steady.get("light") as Light3D
			var energy_before := steady_light.light_energy
			mission._update_weather_fx(1.0)
			assert_in_delta(steady_light.light_energy, energy_before, 0.0001, "steady interior lights should not flicker")
	player.free()
	mission.free()


func test_terrain_overlay_material_and_shader_budgets() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._build_world()
	var mud_mat := mission._ground_patch_material("ground_mud", Color(0.28, 0.24, 0.19, 1.0)) as ShaderMaterial
	assert_is_not_null(mud_mat)
	if mud_mat != null:
		assert_eq(mud_mat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
		assert_true(mud_mat.shader.code.contains("ALPHA"), "ground patches should feather via vertex alpha")
		assert_true(mud_mat.shader.code.contains("single_mode"), "ground patches should support the single-layer gravel/cobble path")
		assert_in_delta(float(mud_mat.get_shader_parameter("patch_opacity")), 1.0, 0.001)
	var grass_mat := mission._ground_patch_material("ground_grass", Color(0.35, 0.36, 0.26, 1.0)) as ShaderMaterial
	if grass_mat != null:
		assert_eq(grass_mat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
	var dirt_mat := mission._ground_patch_material("ground_dirt", Color(0.45, 0.38, 0.29, 1.0)) as ShaderMaterial
	if dirt_mat != null:
		assert_eq(dirt_mat.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
	var terrain_mat := mission._terrain_material(
		Color(0.35, 0.36, 0.26), Color(0.27, 0.24, 0.19), Color(0.45, 0.38, 0.29),
		Color(0.40, 0.39, 0.35), Color(0.56, 0.57, 0.54), 0.25
	) as ShaderMaterial
	assert_is_not_null(terrain_mat)
	if terrain_mat != null:
		assert_in_delta(float(terrain_mat.get_shader_parameter("overlay_mode")), 0.0, 0.001, "base terrain should keep the full blended shader")
	var terrain_code: String = (load(MissionScript.TERRAIN_SHADER_PATH) as Shader).code
	assert_true(terrain_code.contains("overlay_mode"))
	assert_true(terrain_code.contains("overlay_layer"))
	var sky_code: String = (load(MissionScript.SKY_SHADER_PATH) as Shader).code
	assert_true(sky_code.contains("fbm_lite"), "sky shader should keep a cheaper warp fbm")
	assert_false(sky_code.contains("layer_d"), "sky shader should drop the redundant fourth cloud layer")
	# The mission environment keeps SSAO off for the reference GPU frame budget.
	var env_mission: Variant = _new_mission("wwii_patrol")
	env_mission._build_environment(env_mission._environment_palette("wwii"))
	var env_node: WorldEnvironment = null
	for child in env_mission.get_children():
		if child is WorldEnvironment:
			env_node = child as WorldEnvironment
			break
	assert_is_not_null(env_node)
	if env_node != null:
		assert_false(env_node.environment.ssao_enabled)
	env_mission.free()
	mission.free()


func test_enemy_far_throttle_accumulates_pending_delta() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	var player := CharacterBody3D.new()
	player.position = Vector3.ZERO
	mission.add_child(player)
	mission._player = player
	mission._player_state_by_peer[1] = "dead"
	var make_enemy := func(index: int, pos: Vector3) -> Dictionary:
		var node := CharacterBody3D.new()
		node.position = pos
		mission.add_child(node)
		return {
			"index": index, "node": node, "id": "german_soldier", "name": "Test",
			"health": 60, "max_health": 60, "alive": true, "attack_range": 8.0, "damage": 10,
			"fire_cooldown": 0.0, "aiming": false, "aim_timer": 0.0, "burst_left": 0,
			"muzzle": null, "gun": null, "recoil": 0.0, "muzzle_t": 0.0, "hit_t": 0.0,
			"label": null, "hp_bar": null, "aim_glint": null, "aggro": false,
			"home": Vector3(pos.x, 0.0, pos.z), "leash_center": Vector3.ZERO, "leash_radius": 58.0,
		}
	var near_enemy: Dictionary = make_enemy.call(0, Vector3(0.0, 0.0, -10.0))
	var far_enemy: Dictionary = make_enemy.call(1, Vector3(0.0, 0.0, -140.0))
	mission._enemies.clear()
	mission._enemies.append(near_enemy)
	mission._enemies.append(far_enemy)
	mission._update_enemies(0.016)
	assert_false(far_enemy.has("far_ai_pending") and float(far_enemy.get("far_ai_pending", 0.0)) > 0.0, "first update establishes the far throttle window")
	mission._update_enemies(0.016)
	assert_greater(float(far_enemy.get("far_ai_pending", 0.0)), 0.01, "far unengaged enemy should skip updates and accumulate delta")
	assert_greater(float(far_enemy.get("far_ai_timer", 0.0)), 0.0)
	assert_less(float(near_enemy.get("far_ai_pending", 0.0)), 0.0001, "near enemy should keep updating every tick")
	assert_true(near_enemy.has("perception_timer"))
	mission.free()


func test_ambient_actor_spawn_budget_and_lightweight_visual() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	var hill: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("hill_strongpoint", {})
	var center: Vector3 = hill.get("center", Vector3.ZERO)
	var player := CharacterBody3D.new()
	player.position = center
	mission.add_child(player)
	mission._player = player
	mission._build_battlefield()
	var runtime = mission._battlefield
	runtime.update(0.016)
	var first_count: int = runtime.active_actor_count()
	assert_greater(first_count, 0)
	assert_less_equal(first_count, int(RuntimeScript.MAX_ACTOR_SPAWNS_PER_UPDATE), "actor activation should be budgeted per frame")
	runtime.update(0.016)
	var second_count: int = runtime.active_actor_count()
	assert_greater_equal(second_count, first_count)
	assert_less_equal(second_count - first_count, int(RuntimeScript.MAX_ACTOR_SPAWNS_PER_UPDATE))
	var ids: Array = runtime.active_actor_member_ids()
	assert_greater(ids.size(), 0)
	var actor_node: Node3D = runtime.actor_node(int(ids[0]))
	assert_is_not_null(actor_node)
	if actor_node != null:
		var root := actor_node.get_node_or_null("ModelRoot") as Node3D
		assert_is_not_null(root, "ambient actor should use the lightweight ambient model root")
		if root != null:
			assert_is_not_null(root.get_node_or_null("AmbientSoldier"), "ambient actor should use the combined soldier mesh")
			assert_is_not_null(root.get_node_or_null("Gun"), "ambient actor should carry a rifle")
		assert_less_equal(actor_node.get_child_count(), 2, "ambient actor visual should stay low node-count")
	assert_less(RuntimeScript.ACTOR_POSE_MAX_DISTANCE, RuntimeScript.ACTIVATION_RADIUS, "far actors should skip rig posing")
	assert_greater(RuntimeScript.ACTOR_FAR_UPDATE_INTERVAL, 0.0)
	assert_greater(RuntimeScript.MAX_ACTOR_SPAWNS_PER_UPDATE, 0)
	assert_less_equal(RuntimeScript.MAX_ACTOR_SPAWNS_PER_UPDATE, 2)
	mission.free()
