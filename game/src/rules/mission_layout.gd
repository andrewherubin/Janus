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
	layout["player_spawns"] = (site.get("insertion", []) as Array).duplicate()
	layout["objective_positions"] = (site.get("objectives", []) as Array).duplicate()
	layout["extraction_position"] = site.get("extraction", Vector3.ZERO)
	layout["enemy_spawns"] = (site.get("enemy_spawns", []) as Array).duplicate()
	layout["reinforcement_spawns"] = (site.get("reinforcement_spawns", []) as Array).duplicate()
	var assault_def: Dictionary = mission_def.get("assault", {}) if typeof(mission_def.get("assault", {})) == TYPE_DICTIONARY else {}
	var site_objectives: Array = site.get("objectives", [])
	var assault_position: Vector3 = point_to_vec3(assault_def.get("position", []))
	if assault_position == Vector3.ZERO and not site_objectives.is_empty():
		assault_position = site_objectives[0]
	var garrison_positions := points_to_vec3_list(assault_def.get("garrison_positions", []))
	if garrison_positions.is_empty():
		garrison_positions = (site.get("enemy_spawns", []) as Array).duplicate()
	var defense_def: Dictionary = mission_def.get("defense", {}) if typeof(mission_def.get("defense", {})) == TYPE_DICTIONARY else {}
	var defense_waves: Array = []
	for raw_wave in defense_def.get("waves", []):
		var wave_size := int(raw_wave)
		if wave_size > 0:
			defense_waves.append(wave_size)
	var wave_spawns: Array = []
	for raw_pos in site.get("enemy_spawns", []):
		wave_spawns.append(raw_pos)
	for raw_reinforce in site.get("reinforcement_spawns", []):
		if not wave_spawns.has(raw_reinforce):
			wave_spawns.append(raw_reinforce)
	var extraction_position: Vector3 = site.get("extraction", Vector3.ZERO)
	var gameplay_objective_positions: Array = [assault_position, extraction_position]
	layout["assault_enabled"] = not assault_def.is_empty()
	layout["assault_position"] = assault_position
	layout["assault_radius"] = maxf(4.0, float(assault_def.get("radius", 22.0)))
	layout["assault_label"] = str(assault_def.get("label", ""))
	layout["garrison_positions"] = garrison_positions
	layout["defense_waves"] = defense_waves
	layout["defense_wave_delay"] = maxf(0.5, float(defense_def.get("wave_delay_seconds", 4.0)))
	layout["defense_bonus_percent"] = clampf(float(defense_def.get("bonus_xp_percent", 0.0)), 0.0, 1.0)
	layout["defense_label"] = str(defense_def.get("label", ""))
	layout["defense_wave_spawns"] = wave_spawns
	layout["assault_leash_radius"] = maxf(30.0, float(assault_def.get("leash_radius", 58.0)))
	layout["gameplay_objective_positions"] = gameplay_objective_positions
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
		"map_def": {},
		"mission_def": mission_def,
	}
	return layout
