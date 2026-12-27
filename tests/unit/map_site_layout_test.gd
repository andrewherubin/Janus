extends "res://tests/framework/test_case.gd"

## Shared 2 km map, mission sectors, streaming and runtime binding checks.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionLayoutScript = preload("res://game/src/rules/mission_layout.gd")
const GameStateScript = preload("res://game/src/app/game_state.gd")


func _content() -> ContentService:
	return ContentService.new()


func _mission_ids() -> Array[String]:
	return _content().get_mission_ids_for_era("wwii")


func _point_clear(root: Node, point: Vector3, radius: float) -> bool:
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


func _static_body_count(root: Node) -> int:
	var count := 0
	for child in root.get_children():
		if child is StaticBody3D:
			count += 1
	return count


func test_shared_map_data_has_km_dimensions_and_spread_sites() -> void:
	var svc := _content()
	var game_map := svc.get_map("wwii_shared_front")
	assert_false(game_map.is_empty())
	assert_eq(float(game_map.get("half_extent", 0.0)), 1024.0)
	assert_eq(float(game_map.get("ground_size", 0.0)), 2052.0)
	assert_eq(float(game_map.get("outer_terrain_extent", 0.0)), 1536.0)
	assert_eq(float(game_map.get("outer_terrain_step", 0.0)), 32.0)
	var sites: Dictionary = game_map.get("sites", {})
	assert_eq(sites.size(), 4)
	assert_has(sites.keys(), "village_outskirts")
	assert_has(sites.keys(), "hill_strongpoint")
	assert_has(sites.keys(), "supply_depot")
	assert_has(sites.keys(), "woodland_bridge")
	var centers: Array[Vector3] = []
	var profiles: Dictionary = {}
	for key in sites.keys():
		var site: Dictionary = sites[key]
		var center := MissionLayout.point_to_vec3(site.get("center", []))
		assert_less_equal(absf(center.x), 1018.0)
		assert_less_equal(absf(center.z), 1018.0)
		centers.append(center)
		profiles[str(site.get("profile", ""))] = true
	assert_eq(profiles.size(), 4, "each sector should use a distinct dressing profile")
	for i in range(centers.size()):
		for j in range(i + 1, centers.size()):
			assert_greater_equal(centers[i].distance_to(centers[j]), 1000.0, "mission sectors should be spread across the 2 km map")


func test_each_mission_resolves_distinct_site_and_layout() -> void:
	var svc := _content()
	var mission_ids := _mission_ids()
	assert_eq(mission_ids.size(), 4)
	var seen_sites: Dictionary = {}
	var seen_staging: Dictionary = {}
	var seen_extraction: Dictionary = {}
	var seen_objective: Dictionary = {}
	var seen_weather: Dictionary = {}
	var seen_enemies: Dictionary = {}
	for mission_id in mission_ids:
		var mission_def := svc.get_mission(mission_id)
		var mission: Variant = MissionScript.new()
		mission._mission_def = mission_def
		var layout: Dictionary = mission._ensure_layout()
		var site_id := str(layout.get("site_id", ""))
		assert_eq(site_id, str(mission_def.get("site_id", "")))
		assert_false(seen_sites.has(site_id), "mission must bind its own sector")
		seen_sites[site_id] = true
		assert_eq(str(layout.get("site_id", "")), str((layout.get("site", {}) as Dictionary).get("id", "")))
		var staging: Vector3 = layout.get("staging_center", Vector3.ZERO)
		var staging_key := "%.1f|%.1f" % [staging.x, staging.z]
		assert_false(seen_staging.has(staging_key), "staging areas must be distinct")
		seen_staging[staging_key] = true
		var extraction: Vector3 = layout.get("extraction_position", Vector3.ZERO)
		assert_false(seen_extraction.has("%.1f|%.1f" % [extraction.x, extraction.z]))
		seen_extraction["%.1f|%.1f" % [extraction.x, extraction.z]] = true
		var objectives: Array = layout.get("objective_positions", [])
		assert_eq(objectives.size(), 3)
		var first_obj_key := "%.1f|%.1f" % [(objectives[0] as Vector3).x, (objectives[0] as Vector3).z]
		assert_false(seen_objective.has(first_obj_key))
		seen_objective[first_obj_key] = true
		var weather := str(layout.get("weather", ""))
		assert_eq(weather, str(mission_def.get("weather", "")))
		assert_false(seen_weather.has(weather))
		seen_weather[weather] = true
		var enemy_ids: Array = mission_def.get("enemy_ids", [])
		assert_eq((layout.get("enemy_spawns", []) as Array).size(), enemy_ids.size())
		var enemy_key := ",".join(enemy_ids)
		assert_false(seen_enemies.has(enemy_key), "enemy composition should differ between missions")
		seen_enemies[enemy_key] = true
		for pos in layout.get("player_spawns", []):
			var spawn: Vector3 = pos
			assert_less_equal(Vector2(spawn.x - staging.x, spawn.z - staging.z).length(), 20.0, "insertion should stay around its staging area")
		var site_radius := float(layout.get("site_radius", 0.0))
		var site_center: Vector3 = layout.get("site_center", Vector3.ZERO)
		for pos in objectives:
			var p: Vector3 = pos
			assert_less_equal(p.distance_to(site_center), site_radius + 0.1)
		assert_less_equal(extraction.distance_to(site_center), site_radius + 0.1)
		assert_ne(str(mission._mission_setting()), "")
		mission.free()
	assert_eq(seen_weather.size(), 4)
	var settings: Dictionary = {}
	for mission_id in mission_ids:
		settings[str(_content().get_mission(mission_id).get("setting", ""))] = true
	assert_eq(settings.size(), 4, "missions should have distinct settings")


func test_partial_and_missing_mission_bindings_fall_back_cleanly() -> void:
	var partial: Variant = MissionScript.new()
	partial._mission_def = {"id": "wwii_strongpoint", "era": "wwii"}
	var partial_layout: Dictionary = partial._ensure_layout()
	assert_eq(str(partial_layout.get("site_id", "")), "hill_strongpoint")
	assert_eq(str(partial_layout.get("weather", "")), "mud_rain")
	partial.free()
	var legacy: Variant = MissionScript.new()
	legacy._mission_def = {"id": "missing_mission", "era": "wwii"}
	var legacy_layout: Dictionary = legacy._ensure_layout()
	assert_eq(str(legacy_layout.get("site_id", "")), "village_outskirts")
	assert_eq(str(legacy_layout.get("mission_id", "")), "wwii_patrol")
	legacy.free()
	var fallback: Dictionary = MissionLayoutScript.fallback_legacy({"id": "legacy", "era": "wwii"}, "wwii", "legacy_contract")
	assert_eq(float(fallback.get("half_extent", 0.0)), 60.0)
	assert_eq(str(fallback.get("site_id", "")), "legacy_field")
	assert_eq((fallback.get("objective_positions", []) as Array).size(), 3)
	assert_eq(str(fallback.get("weather", "")), "overcast_dawn")


func test_game_state_uses_bound_mission_objective_descriptions() -> void:
	var state = GameStateScript.new()
	var content := _content()
	var contract := ContractData.new("wwii_woodland", "wwii", false, 1.0, "wwii_woodland_ambush")
	var objectives: Array = state._objectives_for_contract(contract)
	var mission_def := content.get_mission("wwii_woodland_ambush")
	var descriptions: Array = mission_def.get("objective_descriptions", [])
	var template: Array = mission_def.get("objective_template", [])
	assert_eq(objectives.size(), template.size())
	assert_greater_equal(objectives.size(), 4)
	assert_eq(objectives[0].id, "wwii_woodland_obj_1")
	assert_eq(objectives[0].kind, str(template[0]))
	assert_eq(objectives[0].description, str(descriptions[0]))
	assert_true(objectives[0].description.contains("bocage"))
	assert_eq(objectives[objectives.size() - 1].kind, "extract")
	var optional_count := 0
	for obj in objectives:
		if obj.optional:
			optional_count += 1
	assert_greater_equal(optional_count, 1, "missions should expose optional side objectives to the runtime")
	var fallback: Array = state._objectives_for_contract(ContractData.new("missing", "wwii", false, 1.0, ""))
	assert_greater_equal(fallback.size(), 4)
	assert_eq(fallback[fallback.size() - 1].kind, "extract")
	var default_legacy: Array = MissionRules.default_objectives("legacy_contract")
	assert_eq(default_legacy.size(), 2)
	assert_eq(default_legacy[0].kind, "capture")
	state.free()


func test_runtime_spawns_objectives_extraction_and_enemies_follow_active_site() -> void:
	var saved_objectives: Array = []
	for obj in GameState.objectives:
		saved_objectives.append(obj)
	var content := _content()
	for mission_id in _mission_ids():
		var mission_def := content.get_mission(mission_id)
		var mission: Variant = MissionScript.new()
		mission._mission_def = mission_def
		var layout: Dictionary = mission._ensure_layout()
		assert_true(bool(layout.get("camp_enabled", false)), "mission should resolve an authored allied camp")
		assert_false(str(layout.get("camp_label", "")).is_empty())
		assert_greater_equal(float(layout.get("camp_radius", 0.0)), 12.0)
		var camp_center: Vector3 = layout.get("camp_center", Vector3.ZERO)
		var staging: Vector3 = layout.get("staging_center", Vector3.ZERO)
		assert_less_equal(Vector2(camp_center.x - staging.x, camp_center.z - staging.z).length(), 0.1)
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
		var gameplay_positions: Array = layout.get("gameplay_objective_positions", [])
		assert_greater_equal(gameplay_positions.size(), 4)
		assert_eq(gameplay_positions.size(), GameState.objectives.size())
		assert_eq(mission._objective_markers.size(), gameplay_positions.size())
		for i in range(gameplay_positions.size()):
			var marker: Node3D = mission._objective_markers[i]
			var expected: Vector3 = gameplay_positions[i]
			assert_in_delta(marker.position.x, expected.x, 0.01)
			assert_in_delta(marker.position.z, expected.z, 0.01)
		assert_is_not_null(mission._extraction_area)
		var marker_root := mission._extraction_area.get_parent() as Node3D
		var extraction: Vector3 = layout.get("extraction_position", Vector3.ZERO)
		assert_in_delta(marker_root.position.x, extraction.x, 0.01)
		assert_in_delta(marker_root.position.z, extraction.z, 0.01)
		mission._build_enemies()
		var spawns: Array = layout.get("garrison_positions", [])
		assert_greater_equal(spawns.size(), 16)
		assert_eq(mission._enemies.size(), spawns.size())
		var enemy_ids: Array = mission_def.get("enemy_ids", [])
		for i in range(spawns.size()):
			var enemy: Dictionary = mission._enemies[i]
			var node := enemy.get("node") as Node3D
			var spawn: Vector3 = spawns[i]
			assert_in_delta(node.position.x, spawn.x, 0.01)
			assert_in_delta(node.position.z, spawn.z, 0.01)
			assert_eq(str(enemy.get("id", "")), str(enemy_ids[i % enemy_ids.size()]))
		var camp_radius := float(layout.get("camp_radius", 22.0))
		for raw_spawn in layout.get("player_spawns", []):
			var spawn_pos: Vector3 = raw_spawn
			assert_less_equal(Vector2(spawn_pos.x - camp_center.x, spawn_pos.z - camp_center.z).length(), camp_radius, "player spawn should sit inside the allied camp")
		mission.free()
	GameState.objectives.clear()
	for obj in saved_objectives:
		GameState.objectives.append(obj)


func test_world_build_has_all_sites_landmarks_sparse_remotes_and_dense_active() -> void:
	var content := _content()
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	mission._build_world()
	var outer := mission.get_node_or_null("OuterTerrain") as MeshInstance3D
	assert_is_not_null(outer, "1 km playable map should sit inside outer visual terrain")
	if outer != null and outer.mesh != null:
		var aabb := outer.mesh.get_aabb()
		assert_greater_equal(aabb.size.x, 3000.0)
		assert_greater_equal(aabb.size.z, 3000.0)
	var active_statics := _static_body_count(mission)
	assert_greater_equal(active_statics, 55, "active mission sector should be fully dressed")
	var remote_ids := ["hill_strongpoint", "supply_depot", "woodland_bridge"]
	for site_id in remote_ids:
		var root := mission.get_node_or_null("RemoteSite_%s" % site_id) as Node3D
		assert_is_not_null(root, "remote sector should have visible sparse landmarks: %s" % site_id)
		if root != null:
			assert_less_equal(root.get_child_count(), 5, "remote sectors should stay sparse before streaming")
			for child in root.get_children():
				assert_false(child is StaticBody3D, "sparse remote landmarks must not block exploration")
		assert_is_not_null(mission.get_node_or_null("RemoteSite_%s/RemoteSiteLabel_%s" % [site_id, site_id]))
	var sign := mission.get_node_or_null("CrossroadsSign") as Label3D
	assert_is_not_null(sign, "crossroads should carry route signage")
	if sign != null:
		for raw_site in layout.get("sites", []):
			var site: Dictionary = raw_site
			assert_true(sign.text.contains(str(site.get("name", ""))), "crossroads sign should list %s" % str(site.get("name", "")))
	for node_name in ["WaterFeature", "FieldPuddles", "HorizonLandmarks", "HorizonHills", "PerimeterTreeline", "CropRows", "FieldBoundaries", "DistantForest", "GrassScatter", "RockScatter", "BushScatter", "BirdsFlock", "DistantPatrol", "HorizonHaze"]:
		assert_is_not_null(mission.get_node_or_null(node_name), "missing shared world feature %s" % node_name)
	var total_multimesh := 0
	for child in mission.get_children():
		if child is MultiMeshInstance3D:
			var mmi := child as MultiMeshInstance3D
			total_multimesh += mmi.multimesh.instance_count
	assert_less_equal(total_multimesh, 9000, "2 km world MultiMesh scatter must stay capped")
	assert_less_equal(_static_body_count(mission) + mission.get_child_count(), 3000, "2 km world graph should stay bounded")
	mission.free()


func test_remote_site_streams_in_full_dressing_when_player_approaches() -> void:
	var content := _content()
	var mission: Variant = MissionScript.new()
	mission._mission_def = content.get_mission("wwii_patrol")
	var layout: Dictionary = mission._ensure_layout()
	mission._build_world()
	var before := _static_body_count(mission)
	var remote_root := mission.get_node_or_null("RemoteSite_hill_strongpoint") as Node3D
	assert_is_not_null(remote_root)
	var hill_site: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("hill_strongpoint", {})
	var center: Vector3 = hill_site.get("center", Vector3.ZERO)
	var player := CharacterBody3D.new()
	player.position = center
	mission.add_child(player)
	mission._player = player
	mission._update_world_streaming()
	assert_true(bool(mission._remote_sites_built.get("hill_strongpoint", false)))
	var after := _static_body_count(mission)
	assert_greater(after, before + 20, "approaching a remote sector should build its dense dressing")
	assert_less_equal(mission._remote_sites_built.size(), 2)
	mission.free()


func test_each_mission_site_clearance_and_weather_world_build() -> void:
	var content := _content()
	for mission_id in _mission_ids():
		var mission_def := content.get_mission(mission_id)
		var mission: Variant = MissionScript.new()
		mission._mission_def = mission_def
		var layout: Dictionary = mission._ensure_layout()
		mission._build_world()
		assert_eq(str(mission._active_weather.get("id", "")), str(mission_def.get("weather", "")))
		assert_eq(str(mission._layout.get("site_id", "")), str(mission_def.get("site_id", "")))
		for pos in layout.get("player_spawns", []):
			assert_true(_point_clear(mission, pos, 0.6), "player spawn blocked in %s" % mission_id)
		for pos in layout.get("objective_positions", []):
			assert_true(_point_clear(mission, pos, 0.8), "objective blocked in %s" % mission_id)
		for pos in layout.get("enemy_spawns", []):
			assert_true(_point_clear(mission, pos, 0.55), "enemy spawn blocked in %s" % mission_id)
		for pos in layout.get("reinforcement_spawns", []):
			assert_true(_point_clear(mission, pos, 0.55), "reinforcement spawn blocked in %s" % mission_id)
		assert_true(_point_clear(mission, layout.get("extraction_position", Vector3.ZERO), 1.0), "extraction blocked in %s" % mission_id)
		# Allied camp: readable, substantial, grounded and clear around the parade/spawn clearing.
		var camp_center: Vector3 = layout.get("camp_center", Vector3.ZERO)
		var camp_radius := float(layout.get("camp_radius", 22.0))
		assert_true(_point_clear(mission, camp_center, 3.0), "camp center clearing blocked in %s" % mission_id)
		assert_equal_float_safe(mission._camp_safe_radius(), maxf(camp_radius + 4.0, float(layout.get("camp_safe_radius", camp_radius + 10.0))))
		var camp_tents := 0
		var camp_allies := 0
		var camp_props := 0
		for child in mission.get_children():
			var child_name := str(child.name)
			if child_name.begins_with("CampTent_"):
				camp_tents += 1
				assert_true(child is StaticBody3D, "camp tents should carry collision")
			elif child_name.begins_with("CampAlly_"):
				camp_allies += 1
			elif child_name.begins_with("Camp"):
				camp_props += 1
			if child_name.begins_with("CampTent_") and child is Node3D:
				var tent_pos := (child as Node3D).position
				assert_less_equal(Vector2(tent_pos.x - camp_center.x, tent_pos.z - camp_center.z).length(), camp_radius + 1.0, "camp tent should sit inside camp radius")
				assert_in_delta(tent_pos.y, mission._terrain_height(tent_pos.x, tent_pos.z), 0.1, "camp tent should be grounded")
		assert_greater_equal(camp_tents, 3, "camp should include authored canvas tents in %s" % mission_id)
		assert_greater_equal(camp_allies, 4, "camp should show allied NPC presence in %s" % mission_id)
		assert_greater_equal(camp_props, 12, "camp should be a substantial position in %s" % mission_id)
		assert_is_not_null(mission.get_node_or_null("StagingSign"), "camp should carry a readable sign/route board")
		assert_greater_equal(mission._flicker_lights.size() + mission.get_child_count(), 1)
		for raw_meta in layout.get("mission_objectives", []):
			var meta: Dictionary = raw_meta
			if str(meta.get("kind", "")) == "extract":
				continue
			var objective_pos: Vector3 = meta.get("position", Vector3.ZERO)
			assert_true(_point_clear(mission, objective_pos, 1.4), "objective landmark blocked by static dressing in %s: %s" % [mission_id, str(meta.get("label", ""))])
			for raw_enemy_pos in meta.get("enemy_positions", []):
				var enemy_pos: Vector3 = raw_enemy_pos
				assert_true(_point_clear(mission, enemy_pos, 0.7), "objective defender spawn blocked in %s: %s" % [mission_id, str(meta.get("label", ""))])
		assert_greater_equal(_static_body_count(mission), 50, "active sector should be densely dressed for %s" % mission_id)
		assert_less_equal(mission._fog_banks.size(), MissionScript.MAX_FOG_BANKS)
		mission.free()


func assert_equal_float_safe(actual: float, expected: float) -> void:
	assert_in_delta(actual, expected, 0.001)
