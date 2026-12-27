class_name MissionLayout
extends RefCounted

## Pure GDScript conversion and fallback helpers for shared map/mission layout data.

const LEGACY_HALF_EXTENT := 60.0
const LEGACY_GROUND_SIZE := 124.0
const LEGACY_OUTER_TERRAIN_EXTENT := 168.0
const LEGACY_OUTER_TERRAIN_STEP := 6.0
const LEGACY_WEATHER_FALLBACKS := {
	"wwii": "overcast_dawn",
	"cold_war": "mud_rain",
	"modern": "dusk_ember",
}


static func point_to_vec3(value: Variant, y: float = 0.0) -> Vector3:
	if typeof(value) == TYPE_ARRAY or typeof(value) == TYPE_PACKED_FLOAT32_ARRAY:
		var arr: Array = value if typeof(value) == TYPE_ARRAY else Array(value)
		if arr.size() >= 2:
			return Vector3(float(arr[0]), y, float(arr[1]))
	return Vector3.ZERO


static func points_to_vec3_list(values: Variant, y: float = 0.0) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if typeof(values) != TYPE_ARRAY:
		return result
	for raw in values:
		result.append(point_to_vec3(raw, y))
	return result


static func size_to_vec2(value: Variant) -> Vector2:
	if typeof(value) == TYPE_ARRAY or typeof(value) == TYPE_PACKED_FLOAT32_ARRAY:
		var arr: Array = value if typeof(value) == TYPE_ARRAY else Array(value)
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ONE


static func resolve_site(site_id: String, site_def: Dictionary) -> Dictionary:
	var center := point_to_vec3(site_def.get("center", [0.0, 0.0]))
	return {
		"id": str(site_def.get("id", site_id)),
		"name": str(site_def.get("name", site_id)),
		"landmark": str(site_def.get("landmark", "")),
		"description": str(site_def.get("description", "")),
		"setting": str(site_def.get("setting", "")),
		"profile": str(site_def.get("profile", "village")),
		"center": center,
		"radius": maxf(1.0, float(site_def.get("radius", 72.0))),
		"staging_center": point_to_vec3(site_def.get("staging_center", [0.0, 0.0])),
		"staging_label": str(site_def.get("staging_label", site_id)),
		"insertion": points_to_vec3_list(site_def.get("insertion", [])),
		"objectives": points_to_vec3_list(site_def.get("objectives", [])),
		"extraction": point_to_vec3(site_def.get("extraction", [0.0, 0.0])),
		"enemy_spawns": points_to_vec3_list(site_def.get("enemy_spawns", [])),
		"reinforcement_spawns": points_to_vec3_list(site_def.get("reinforcement_spawns", [])),
	}


static func resolve_map(map_def: Dictionary) -> Dictionary:
	var roads: Array = []
	for raw_road in map_def.get("roads", []):
		if typeof(raw_road) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw_road
		roads.append({
			"id": str(road.get("id", "road")),
			"a": point_to_vec3(road.get("from", [0.0, 0.0])),
			"b": point_to_vec3(road.get("to", [0.0, 0.0])),
			"width": maxf(0.5, float(road.get("width", 4.0))),
		})
	var fields: Array = []
	for raw_field in map_def.get("fields", []):
		if typeof(raw_field) != TYPE_DICTIONARY:
			continue
		var field: Dictionary = raw_field
		fields.append({
			"center": point_to_vec3(field.get("center", [0.0, 0.0])),
			"size": size_to_vec2(field.get("size", [20.0, 20.0])),
			"yaw": float(field.get("yaw", 0.0)),
			"kind": str(field.get("kind", "field_olive")),
		})
	var mud_patches: Array = []
	for raw_mud in map_def.get("mud_patches", []):
		if typeof(raw_mud) != TYPE_DICTIONARY:
			continue
		var mud: Dictionary = raw_mud
		mud_patches.append({
			"center": point_to_vec3(mud.get("center", [0.0, 0.0])),
			"size": size_to_vec2(mud.get("size", [4.0, 3.0])),
			"yaw": float(mud.get("yaw", 0.0)),
		})
	var puddles: Array = []
	for raw_puddle in map_def.get("puddles", []):
		if typeof(raw_puddle) != TYPE_DICTIONARY:
			continue
		var puddle: Dictionary = raw_puddle
		puddles.append({
			"center": point_to_vec3(puddle.get("center", [0.0, 0.0])),
			"size": size_to_vec2(puddle.get("size", [1.4, 0.9])),
			"yaw": float(puddle.get("yaw", 0.0)),
		})
	var craters: Array = []
	for raw_crater in map_def.get("craters", []):
		if typeof(raw_crater) != TYPE_DICTIONARY:
			continue
		var crater: Dictionary = raw_crater
		craters.append({
			"center": point_to_vec3(crater.get("center", [0.0, 0.0])),
			"radius": maxf(0.4, float(crater.get("radius", 1.0))),
		})
	var water: Dictionary = map_def.get("water", {})
	var pond_raw: Dictionary = water.get("pond", {})
	var pond := {
		"center": point_to_vec3(pond_raw.get("center", [0.0, 0.0])),
		"radii": size_to_vec2(pond_raw.get("radii", [5.4, 3.5])),
	}
	var creek: Array[Vector3] = points_to_vec3_list(water.get("creek", []))
	var crossroads_raw: Dictionary = map_def.get("crossroads", {})
	var crossroads := {
		"center": point_to_vec3(crossroads_raw.get("center", [0.0, 0.0])),
		"name": str(crossroads_raw.get("name", "Crossroads")),
		"description": str(crossroads_raw.get("description", "")),
	}
	var hamlets: Array = []
	for raw_hamlet in map_def.get("hamlets", []):
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hamlet: Dictionary = raw_hamlet
		hamlets.append({
			"id": str(hamlet.get("id", "hamlet")),
			"name": str(hamlet.get("name", "")),
			"center": point_to_vec3(hamlet.get("center", [0.0, 0.0])),
			"yaw": float(hamlet.get("yaw", 0.0)),
		})
	var landmarks: Array = []
	for raw_landmark in map_def.get("landmarks", []):
		if typeof(raw_landmark) != TYPE_DICTIONARY:
			continue
		var landmark: Dictionary = raw_landmark
		landmarks.append({
			"id": str(landmark.get("id", "landmark")),
			"kind": str(landmark.get("kind", "")),
			"center": point_to_vec3(landmark.get("center", [0.0, 0.0])),
			"yaw": float(landmark.get("yaw", 0.0)),
		})
	var sites: Array = []
	var sites_by_id: Dictionary = {}
	var raw_sites: Variant = map_def.get("sites", {})
	if typeof(raw_sites) == TYPE_DICTIONARY:
		var site_dict: Dictionary = raw_sites
		var site_ids: Array = site_dict.keys()
		site_ids.sort()
		for key in site_ids:
			var raw_site: Variant = site_dict[key]
			if typeof(raw_site) != TYPE_DICTIONARY:
				continue
			var resolved := resolve_site(str(key), raw_site)
			sites.append(resolved)
			sites_by_id[str(key)] = resolved
	var half_extent := maxf(1.0, float(map_def.get("half_extent", LEGACY_HALF_EXTENT)))
	var outer_extent := maxf(half_extent + 1.0, float(map_def.get("outer_terrain_extent", LEGACY_OUTER_TERRAIN_EXTENT)))
	return {
		"id": str(map_def.get("id", "wwii_shared_front")),
		"era": str(map_def.get("era", "wwii")),
		"name": str(map_def.get("name", "Normandy Crossroads")),
		"description": str(map_def.get("description", "")),
		"half_extent": half_extent,
		"ground_size": maxf(half_extent * 2.0, float(map_def.get("ground_size", half_extent * 2.0 + 4.0))),
		"outer_terrain_extent": outer_extent,
		"outer_terrain_step": maxf(1.0, float(map_def.get("outer_terrain_step", LEGACY_OUTER_TERRAIN_STEP))),
		"elevation": map_def.get("elevation", {}),
		"roads": roads,
		"fields": fields,
		"mud_patches": mud_patches,
		"craters": craters,
		"puddles": puddles,
		"pond": pond,
		"creek": creek,
		"crossroads": crossroads,
		"hamlets": hamlets,
		"landmarks": landmarks,
		"sites": sites,
		"sites_by_id": sites_by_id,
	}


static func terrain_height_at(layout: Dictionary, x: float, z: float) -> float:
	var model := TerrainHeight.new(layout)
	return model.height_at(x, z)


static func _default_hold_seconds(kind: String) -> float:
	match kind:
		"capture":
			return 3.0
		"secure":
			return 2.6
		"clear":
			return 1.5
		"destroy":
			return 2.5
		"recon":
			return 2.2
		"retrieve":
			return 1.4
		"defend", "hold":
			return 0.0
		"extract":
			return 2.0
		_:
			return 2.5


static func _default_prop_for_kind(kind: String) -> String:
	match kind:
		"capture":
			return "flag"
		"secure":
			return "farmhouse"
		"clear":
			return "checkpoint"
		"destroy":
			return "cache"
		"recon":
			return "observation"
		"retrieve":
			return "intel"
		"defend", "hold":
			return "observation"
		_:
			return ""


static func _default_objective_radius(kind: String) -> float:
	match kind:
		"capture", "secure":
			return 11.0
		"defend", "hold":
			return 14.0
		"retrieve":
			return 8.0
		"extract":
			return 4.0
		_:
			return 10.0


static func from_defs(
	map_def: Dictionary, site_id: String, mission_def: Dictionary, era: String, contract_id: String
) -> Dictionary:
	var resolved := resolve_map(map_def)
	var sites_by_id: Dictionary = resolved["sites_by_id"]
	var site: Dictionary = {}
	if sites_by_id.has(site_id):
		site = sites_by_id[site_id]
	elif not (resolved["sites"] as Array).is_empty():
		site = (resolved["sites"] as Array)[0]
		site_id = str(site.get("id", ""))
	var layout: Dictionary = resolved.duplicate(true)
	layout["mission_id"] = str(mission_def.get("id", contract_id))
	layout["mission_name"] = str(mission_def.get("name", ""))
	layout["era"] = era if era != "" else str(resolved.get("era", "wwii"))
	layout["weather"] = str(mission_def.get("weather", mission_def.get("atmosphere", "")))
	layout["setting"] = str(mission_def.get("setting", site.get("setting", "")))
	layout["contract_id"] = contract_id
	layout["site_id"] = site_id
	layout["site"] = site
	layout["sites_by_id"] = sites_by_id
	layout["site_name"] = str(site.get("name", ""))
	layout["site_description"] = str(site.get("description", ""))
	layout["site_landmark"] = str(site.get("landmark", ""))
	layout["site_profile"] = str(site.get("profile", "village"))
	layout["site_radius"] = float(site.get("radius", 72.0))
	layout["site_center"] = site.get("center", Vector3.ZERO)
	layout["staging_center"] = site.get("staging_center", Vector3.ZERO)
	layout["staging_label"] = str(site.get("staging_label", site_id))
	layout["objective_positions"] = (site.get("objectives", []) as Array).duplicate()
	layout["extraction_position"] = site.get("extraction", Vector3.ZERO)
	layout["enemy_spawns"] = (site.get("enemy_spawns", []) as Array).duplicate()
	layout["reinforcement_spawns"] = (site.get("reinforcement_spawns", []) as Array).duplicate()

	var assault_def: Dictionary = mission_def.get("assault", {}) if typeof(mission_def.get("assault", {})) == TYPE_DICTIONARY else {}
	var site_objectives: Array = site.get("objectives", [])
	var extraction_position: Vector3 = site.get("extraction", Vector3.ZERO)
	var site_center: Vector3 = site.get("center", Vector3.ZERO)
	var assault_position: Vector3 = point_to_vec3(assault_def.get("position", []))
	if assault_position == Vector3.ZERO and not site_objectives.is_empty():
		assault_position = site_objectives[0]
	if assault_position == Vector3.ZERO:
		assault_position = site_center
	var assault_garrison := points_to_vec3_list(assault_def.get("garrison_positions", []))
	if assault_garrison.is_empty():
		assault_garrison = points_to_vec3_list(site.get("enemy_spawns", []))

	var camp_def: Dictionary = mission_def.get("camp", {}) if typeof(mission_def.get("camp", {})) == TYPE_DICTIONARY else {}
	var camp_center: Vector3 = site.get("staging_center", Vector3.ZERO)
	var camp_radius := clampf(float(camp_def.get("radius", 22.0)), 8.0, 40.0)
	var camp_safe_radius := maxf(camp_radius + 4.0, float(camp_def.get("safe_radius", camp_radius + 10.0)))
	var camp_label := str(camp_def.get("label", site.get("staging_label", site_id)))
	var camp_description := str(camp_def.get("description", "Allied forward staging camp"))
	var player_spawns := points_to_vec3_list(camp_def.get("spawn_positions", []))
	if player_spawns.is_empty():
		player_spawns = (site.get("insertion", []) as Array).duplicate()
	layout["player_spawns"] = player_spawns
	layout["camp_center"] = camp_center
	layout["camp_radius"] = camp_radius
	layout["camp_safe_radius"] = camp_safe_radius
	layout["camp_label"] = camp_label
	layout["camp_description"] = camp_description
	layout["camp_enabled"] = not camp_def.is_empty()

	var template_raw: Variant = mission_def.get("objective_template", [])
	var template: Array = template_raw if typeof(template_raw) == TYPE_ARRAY else []
	if template.is_empty():
		template = ["capture", "extract"]
	var descriptions_raw: Variant = mission_def.get("objective_descriptions", [])
	var descriptions: Array = descriptions_raw if typeof(descriptions_raw) == TYPE_ARRAY else []
	var raw_objectives: Array = mission_def.get("objectives", []) if typeof(mission_def.get("objectives", [])) == TYPE_ARRAY else []
	var last_non_extract := -1
	for i in range(template.size() - 1, -1, -1):
		if str(template[i]) != "extract":
			last_non_extract = i
			break
	if last_non_extract < 0:
		last_non_extract = maxi(0, template.size() - 1)

	var mission_objectives: Array = []
	var gameplay_positions: Array = []
	var objective_enemy_positions: Array = []
	var all_enemies: Array = []
	for i in range(template.size()):
		var kind := str(template[i])
		var raw_obj: Dictionary = {}
		if i < raw_objectives.size() and typeof(raw_objectives[i]) == TYPE_DICTIONARY:
			raw_obj = raw_objectives[i]
		var description := str(raw_obj.get("description", ""))
		if description == "" and i < descriptions.size():
			description = str(descriptions[i])
		if description == "":
			description = "Objective %d" % (i + 1)
		var label := str(raw_obj.get("label", kind.capitalize()))
		var prop := str(raw_obj.get("prop", _default_prop_for_kind(kind)))
		var optional_flag := bool(raw_obj.get("optional", false))
		var pos := Vector3.ZERO
		if kind == "extract":
			pos = extraction_position
		elif raw_obj.has("position"):
			pos = point_to_vec3(raw_obj.get("position"))
		elif i == last_non_extract:
			pos = assault_position
		elif i < site_objectives.size():
			pos = site_objectives[i]
		else:
			pos = site_center + Vector3(float(i) * 3.0, 0.0, 0.0)
		var radius := _default_objective_radius(kind)
		if raw_obj.has("radius"):
			radius = float(raw_obj.get("radius", radius))
		radius = clampf(radius, 3.0, 30.0)
		var hold_seconds := _default_hold_seconds(kind)
		if raw_obj.has("hold_seconds"):
			hold_seconds = clampf(float(raw_obj.get("hold_seconds", hold_seconds)), 0.0, 15.0)
		var duration_seconds := clampf(float(raw_obj.get("duration_seconds", 8.0)), 1.0, 60.0)
		var enemies := points_to_vec3_list(raw_obj.get("enemy_positions", []))
		if enemies.is_empty() and kind != "extract" and i == last_non_extract and not assault_garrison.is_empty():
			enemies = assault_garrison.duplicate()
		var enemy_flat: Array[Vector3] = []
		for enemy_pos in enemies:
			var epos: Vector3 = enemy_pos
			enemy_flat.append(epos)
			all_enemies.append(epos)
		gameplay_positions.append(pos)
		objective_enemy_positions.append(enemy_flat)
		mission_objectives.append({
			"index": i,
			"kind": kind,
			"description": description,
			"label": label,
			"prop": prop,
			"position": pos,
			"radius": radius,
			"hold_seconds": hold_seconds,
			"duration_seconds": duration_seconds,
			"optional": optional_flag,
			"enemy_positions": enemy_flat,
		})

	var defense_def: Dictionary = mission_def.get("defense", {}) if typeof(mission_def.get("defense", {})) == TYPE_DICTIONARY else {}
	var defense_waves: Array = []
	for raw_wave in defense_def.get("waves", []):
		var wave_size := int(raw_wave)
		if wave_size > 0:
			defense_waves.append(wave_size)
	var wave_spawns: Array = []
	var explicit_wave_spawns := points_to_vec3_list(defense_def.get("wave_spawn_positions", []))
	if not explicit_wave_spawns.is_empty():
		for raw_pos in explicit_wave_spawns:
			wave_spawns.append(raw_pos)
	else:
		for raw_pos in site.get("enemy_spawns", []):
			wave_spawns.append(raw_pos)
		for raw_reinforce in site.get("reinforcement_spawns", []):
			if not wave_spawns.has(raw_reinforce):
				wave_spawns.append(raw_reinforce)

	layout["assault_enabled"] = not assault_def.is_empty()
	layout["assault_position"] = assault_position
	layout["assault_radius"] = maxf(4.0, float(assault_def.get("radius", 22.0)))
	layout["assault_label"] = str(assault_def.get("label", ""))
	layout["garrison_positions"] = all_enemies if not all_enemies.is_empty() else assault_garrison.duplicate()
	layout["mission_objectives"] = mission_objectives
	layout["objective_enemy_positions"] = objective_enemy_positions
	layout["final_objective_index"] = last_non_extract
	layout["defense_waves"] = defense_waves
	layout["defense_wave_delay"] = maxf(0.5, float(defense_def.get("wave_delay_seconds", 4.0)))
	layout["defense_bonus_percent"] = clampf(float(defense_def.get("bonus_xp_percent", 0.0)), 0.0, 1.0)
	layout["defense_label"] = str(defense_def.get("label", ""))
	layout["defense_wave_spawns"] = wave_spawns
	layout["assault_leash_radius"] = maxf(30.0, float(assault_def.get("leash_radius", 58.0)))
	layout["gameplay_objective_positions"] = gameplay_positions
	layout["map_def"] = map_def
	layout["mission_def"] = mission_def
	return layout


static func _legacy_site() -> Dictionary:
	return {
		"id": "legacy_field",
		"name": "Legacy Field",
		"landmark": "Old field lane",
		"description": "Legacy 120 m fallback battlefield",
		"setting": "WWII Field Outpost",
		"profile": "village",
		"center": Vector3(0.0, 0.0, 0.0),
		"radius": 72.0,
		"staging_center": Vector3(0.0, 0.0, 48.0),
		"staging_label": "Field staging area",
		"insertion": [
			Vector3(0.0, 0.0, 48.0),
			Vector3(2.4, 0.0, 48.0),
			Vector3(-2.4, 0.0, 48.0),
			Vector3(4.8, 0.0, 48.0),
		],
		"objectives": [
			Vector3(-34.0, 0.0, 12.0),
			Vector3(4.0, 0.0, -38.0),
			Vector3(42.0, 0.0, 26.0),
		],
		"extraction": Vector3(42.0, 0.0, 26.0),
		"enemy_spawns": [
			Vector3(-25.0, 0.0, 8.0),
			Vector3(2.0, 0.0, -12.0),
			Vector3(6.0, 0.0, -30.0),
		],
		"reinforcement_spawns": [
			Vector3(-46.0, 0.0, 34.0),
			Vector3(20.0, 0.0, -44.0),
			Vector3(50.0, 0.0, 4.0),
		],
	}


static func _legacy_roads() -> Array:
	return [
		{"id": "legacy_staging", "a": Vector3(0, 0, 58), "b": Vector3(0, 0, -8), "width": 5.0},
		{"id": "legacy_strongpoint", "a": Vector3(0, 0, -8), "b": Vector3(4, 0, -38), "width": 4.6},
		{"id": "legacy_village", "a": Vector3(0, 0, 6), "b": Vector3(-34, 0, 12), "width": 4.0},
		{"id": "legacy_extraction", "a": Vector3(0, 0, 26), "b": Vector3(42, 0, 26), "width": 4.0},
		{"id": "legacy_village_north", "a": Vector3(-34, 0, 12), "b": Vector3(-30, 0, 42), "width": 3.0},
		{"id": "legacy_ridge", "a": Vector3(4, 0, -38), "b": Vector3(26, 0, -46), "width": 3.0},
	]


static func _legacy_fields() -> Array:
	return [
		{"center": Vector3(24, 0, 26), "size": Vector2(26, 18), "yaw": -8.0, "kind": "field_dry"},
		{"center": Vector3(-10, 0, 34), "size": Vector2(22, 16), "yaw": 12.0, "kind": "field_olive"},
		{"center": Vector3(28, 0, -22), "size": Vector2(22, 20), "yaw": 6.0, "kind": "field_green"},
		{"center": Vector3(-38, 0, -22), "size": Vector2(18, 22), "yaw": -12.0, "kind": "field_dry"},
		{"center": Vector3(-40, 0, 36), "size": Vector2(20, 16), "yaw": 4.0, "kind": "field_green"},
		{"center": Vector3(22, 0, -48), "size": Vector2(22, 12), "yaw": -3.0, "kind": "field_olive"},
		{"center": Vector3(14, 0, 8), "size": Vector2(16, 12), "yaw": -18.0, "kind": "field_green"},
		{"center": Vector3(-26, 0, -12), "size": Vector2(14, 12), "yaw": 16.0, "kind": "field_olive"},
	]


static func _legacy_mud_patches() -> Array:
	var defs := [
		[Vector3(-6, 0, -30), Vector2(8.0, 4.6), -6.0],
		[Vector3(14, 0, -30), Vector2(7.2, 4.4), 9.0],
		[Vector3(-18, 0, 17), Vector2(5.8, 3.8), -24.0],
		[Vector3(28, 0, 12), Vector2(5.4, 3.2), 18.0],
		[Vector3(-1, 0, 24), Vector2(4.6, 2.6), 5.0],
		[Vector3(20, 0, 26), Vector2(4.4, 2.3), -4.0],
		[Vector3(-20, 0, 12), Vector2(4.8, 2.8), 8.0],
		[Vector3(-30, 0, 35), Vector2(3.8, 2.6), -10.0],
		[Vector3(4, 0, -24), Vector2(3.8, 2.6), 12.0],
		[Vector3(-36, 0, -24), Vector2(4.6, 2.8), -14.0],
	]
	var result: Array = []
	for d in defs:
		result.append({"center": d[0], "size": d[1], "yaw": float(d[2])})
	return result


static func _legacy_puddles() -> Array:
	var defs := [
		[Vector3(-9, 0, 20), Vector2(1.7, 1.1), 20.0], [Vector3(14, 0, 22), Vector2(1.4, 0.9), -30.0],
		[Vector3(22, 0, 30), Vector2(2.0, 1.2), 12.0], [Vector3(-16, 0, 15), Vector2(1.5, 1.0), 44.0],
		[Vector3(-24, 0, -6), Vector2(1.8, 1.1), -18.0], [Vector3(18, 0, -16), Vector2(1.6, 1.0), 8.0],
		[Vector3(-10, 0, -26), Vector2(1.9, 1.2), 32.0], [Vector3(30, 0, -8), Vector2(1.5, 0.85), -42.0],
	]
	var result: Array = []
	for d in defs:
		result.append({"center": d[0], "size": d[1], "yaw": float(d[2])})
	return result


static func _legacy_craters() -> Array:
	var defs := [
		[Vector3(-6, 0, 24), 1.4], [Vector3(14, 0, 8), 1.2], [Vector3(-12, 0, -10), 1.4],
		[Vector3(28, 0, -26), 1.5], [Vector3(-42, 0, 14), 1.2], [Vector3(10, 0, -26), 1.3],
		[Vector3(-28, 0, 5), 1.2], [Vector3(22, 0, 34), 1.1], [Vector3(-18, 0, -38), 1.35],
	]
	var result: Array = []
	for d in defs:
		result.append({"center": d[0], "radius": float(d[1])})
	return result


static func fallback_legacy(mission_def: Dictionary = {}, era: String = "wwii", contract_id: String = "") -> Dictionary:
	var site := _legacy_site()
	var weather := str(mission_def.get("weather", mission_def.get("atmosphere", "")))
	if weather == "":
		weather = str(LEGACY_WEATHER_FALLBACKS.get(era, "overcast_dawn"))
	var layout := {
		"id": "legacy_field",
		"era": era,
		"name": "Legacy Field",
		"description": "Legacy 120 m fallback map",
		"half_extent": LEGACY_HALF_EXTENT,
		"ground_size": LEGACY_GROUND_SIZE,
		"outer_terrain_extent": LEGACY_OUTER_TERRAIN_EXTENT,
		"outer_terrain_step": LEGACY_OUTER_TERRAIN_STEP,
		"elevation": {},
		"roads": _legacy_roads(),
		"fields": _legacy_fields(),
		"mud_patches": _legacy_mud_patches(),
		"craters": _legacy_craters(),
		"puddles": _legacy_puddles(),
		"pond": {"center": Vector3(34, 0, -7), "radii": Vector2(5.4, 3.5)},
		"creek": [
			Vector3(58.5, 0, -20), Vector3(53.5, 0, -17), Vector3(48, 0, -14.6),
			Vector3(43, 0, -12), Vector3(38.6, 0, -9.6), Vector3(35, 0, -7.6),
		],
		"crossroads": {"center": Vector3(0, 0, 0), "name": "Legacy Crossroads", "description": ""},
		"hamlets": [],
		"landmarks": [],
		"sites": [site],
		"sites_by_id": {"legacy_field": site},
		"mission_id": str(mission_def.get("id", contract_id)),
		"mission_name": str(mission_def.get("name", "")),
		"weather": weather,
		"setting": str(mission_def.get("setting", site.get("setting", ""))),
		"contract_id": contract_id,
		"site_id": "legacy_field",
		"site": site,
		"site_name": str(site.get("name", "")),
		"site_description": str(site.get("description", "")),
		"site_landmark": str(site.get("landmark", "")),
		"site_profile": str(site.get("profile", "village")),
		"site_radius": float(site.get("radius", 72.0)),
		"site_center": site["center"],
		"staging_center": site["staging_center"],
		"staging_label": str(site.get("staging_label", "")),
		"camp_center": site["staging_center"],
		"camp_radius": 22.0,
		"camp_safe_radius": 32.0,
		"camp_label": str(site.get("staging_label", "Legacy field staging area")),
		"camp_description": "Legacy field staging area",
		"camp_enabled": false,
		"player_spawns": site["insertion"],
		"objective_positions": site["objectives"],
		"extraction_position": site["extraction"],
		"enemy_spawns": site["enemy_spawns"],
		"reinforcement_spawns": site["reinforcement_spawns"],
		"assault_enabled": false,
		"assault_position": site["objectives"][0] if not (site["objectives"] as Array).is_empty() else site["center"],
		"assault_radius": 18.0,
		"assault_label": "",
		"garrison_positions": site["enemy_spawns"],
		"defense_waves": [],
		"defense_wave_delay": 4.0,
		"defense_bonus_percent": 0.0,
		"defense_label": "",
		"defense_wave_spawns": site["enemy_spawns"] + site["reinforcement_spawns"],
		"assault_leash_radius": 58.0,
		"gameplay_objective_positions": [site["objectives"][0], site["extraction"]],
		"final_objective_index": 0,
		"map_def": {},
		"mission_def": mission_def,
	}
	var legacy_pos0: Vector3 = site["objectives"][0] if not (site["objectives"] as Array).is_empty() else site["center"]
	var legacy_pos1: Vector3 = site["extraction"]
	var legacy_enemy_arr: Array[Vector3] = []
	for raw_enemy in site["enemy_spawns"]:
		var ep: Vector3 = raw_enemy
		legacy_enemy_arr.append(ep)
	var legacy_empty: Array[Vector3] = []
	layout["mission_objectives"] = [
		{
			"index": 0, "kind": "capture", "description": "Seize the objective", "label": "Objective",
			"prop": "flag", "position": legacy_pos0, "radius": 11.0, "hold_seconds": 3.0,
			"duration_seconds": 8.0, "optional": false, "enemy_positions": legacy_enemy_arr,
		},
		{
			"index": 1, "kind": "extract", "description": "Reach extraction", "label": "Extraction",
			"prop": "", "position": legacy_pos1, "radius": 4.0, "hold_seconds": 2.0,
			"duration_seconds": 8.0, "optional": false, "enemy_positions": legacy_empty,
		},
	]
	layout["objective_enemy_positions"] = [legacy_enemy_arr, legacy_empty]
	return layout
