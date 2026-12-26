extends "res://tests/framework/test_case.gd"

## Imported 3D model asset tests (OBJ + MTL pipeline and mission fallbacks).

const MODEL_DIR := "res://game/assets/models/"
const TEXTURE_DIR := "res://game/assets/textures/"
const MissionScript = preload("res://game/src/ui/mission.gd")
const EXPECTED_MODELS: Array[String] = [
	"rifle_m24",
	"pistol_1911",
	"mg_browning",
	"shotgun_12ga",
	"rifle_30cal",
	"view_rifle_m24",
	"view_pistol_1911",
	"view_mg_browning",
	"view_shotgun_12ga",
	"view_rifle_30cal",
	"ally_torso",
	"ally_leg",
	"ally_arm_l",
	"ally_arm_r",
	"enemy_torso",
	"enemy_leg",
	"enemy_arm_l",
	"enemy_arm_r",
	"officer_torso",
	"soldier_ally",
	"soldier_enemy",
	"soldier_officer",
	"crate",
	"sandbag",
	"barrel",
	"hut",
	"watchtower",
	"radio",
	"flagpole",
	"flag",
	"beacon",
	"pine_tree",
	"village_house",
	"ruin_wall",
	"bunker",
	"trench",
	"rock_cluster",
	"fence",
	"dead_tree",
	"barn",
	"chapel",
	"haystack",
	"well",
	"cart",
	"telegraph_pole",
	"tank_trap",
	"barbed_wire",
	"artillery",
	"wrecked_truck",
	"bush",
	"hedgerow",
	"rubble_pile",
	"grass_tuft",
	"stone_wall",
]


const DETAILED_TEXTURE_BASES: Array[String] = [
	"ground_grass", "ground_mud", "ground_dirt", "plaster", "brick", "concrete",
	"wood", "roof", "metal", "rock", "foliage", "fabric", "water",
]
const DETAILED_AO_TEXTURES: Array[String] = [
	"ground_grass", "ground_mud", "plaster", "brick", "concrete", "wood",
	"roof", "metal", "rock", "foliage", "fabric",
]
const DETAILED_METAL_TEXTURES: Array[String] = ["roof", "metal"]


func _load_mesh(model_name: String) -> Mesh:
	var path := MODEL_DIR + model_name + ".obj"
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is Mesh:
		return res as Mesh
	return null


func _material_names(mesh: Mesh) -> Array[String]:
	var names: Array[String] = []
	for i in range(mesh.get_surface_count()):
		var mat = mesh.surface_get_material(i)
		if mat is StandardMaterial3D:
			names.append(str((mat as StandardMaterial3D).resource_name))
	return names


func _new_mission() -> Variant:
	return MissionScript.new()


func test_obj_and_mtl_sources_exist_for_every_model() -> void:
	for model_name in EXPECTED_MODELS:
		var obj_path := MODEL_DIR + model_name + ".obj"
		var mtl_path := MODEL_DIR + model_name + ".mtl"
		assert_true(FileAccess.file_exists(obj_path), "missing OBJ source: %s" % model_name)
		assert_true(FileAccess.file_exists(mtl_path), "missing MTL source: %s" % model_name)
		var mtl_text := FileAccess.get_file_as_string(mtl_path)
		assert_true(mtl_text.contains("newmtl "), "MTL has no materials: %s" % model_name)
		var obj_text := FileAccess.get_file_as_string(obj_path)
		assert_true(obj_text.contains("mtllib %s.mtl" % model_name), "OBJ does not reference its MTL: %s" % model_name)
		assert_true(obj_text.contains("usemtl "), "OBJ has no material assignments: %s" % model_name)


func test_models_import_as_multi_surface_meshes_with_materials() -> void:
	for model_name in EXPECTED_MODELS:
		var mesh := _load_mesh(model_name)
		assert_is_not_null(mesh, "model did not import as Mesh: %s" % model_name)
		if mesh == null:
			continue
		assert_greater(mesh.get_surface_count(), 0, "model has no surfaces: %s" % model_name)
		for i in range(mesh.get_surface_count()):
			var mat = mesh.surface_get_material(i)
			assert_true(mat is StandardMaterial3D, "%s surface %d has no StandardMaterial3D" % [model_name, i])
		var aabb := mesh.get_aabb()
		assert_greater(aabb.size.length(), 0.01, "model bounds are degenerate: %s" % model_name)


func test_models_keep_expected_embedded_materials() -> void:
	var rifle := _load_mesh("rifle_m24")
	assert_is_not_null(rifle)
	var rifle_mats := _material_names(rifle)
	assert_true(rifle_mats.has("wood"), "rifle should keep its wood stock material")
	assert_true(rifle_mats.has("steel_dark"), "rifle should keep its steel material")

	var view := _load_mesh("view_rifle_m24")
	assert_is_not_null(view)
	var view_mats := _material_names(view)
	assert_true(view_mats.has("sleeve_ally"), "view model should include sleeve material")
	assert_true(view_mats.has("glove"), "view model should include glove material")

	var soldier := _load_mesh("soldier_enemy")
	assert_is_not_null(soldier)
	var soldier_mats := _material_names(soldier)
	assert_true(soldier_mats.has("uniform_enemy"), "enemy soldier should include enemy uniform")
	assert_true(soldier_mats.has("helmet_enemy"), "enemy soldier should include enemy helmet")

	var beacon := _load_mesh("beacon")
	assert_is_not_null(beacon)
	assert_true(_material_names(beacon).has("lamp_green"), "beacon should include its signal lamp material")


func test_environment_landmark_models_keep_expected_materials() -> void:
	var house := _load_mesh("village_house")
	assert_is_not_null(house)
	var house_mats := _material_names(house)
	for mat in ["plaster", "roof_dark", "glass_dark", "brick", "wood_dark", "brass"]:
		assert_true(house_mats.has(mat), "village_house should include material %s" % mat)

	var bunker := _load_mesh("bunker")
	assert_is_not_null(bunker)
	var bunker_mats := _material_names(bunker)
	for mat in ["concrete", "concrete_dark", "steel_dark", "earth", "sandbag", "metal_rust"]:
		assert_true(bunker_mats.has(mat), "bunker should include material %s" % mat)

	var trench := _load_mesh("trench")
	assert_is_not_null(trench)
	var trench_mats := _material_names(trench)
	for mat in ["earth", "earth_dark", "wood", "plank", "sandbag", "roof_dark", "barrel_green"]:
		assert_true(trench_mats.has(mat), "trench should include material %s" % mat)

	var rocks := _load_mesh("rock_cluster")
	assert_is_not_null(rocks)
	var rock_mats := _material_names(rocks)
	assert_true(rock_mats.has("rock") and rock_mats.has("rock_dark") and rock_mats.has("moss"), "rock_cluster should include rock and moss materials")

	var fence := _load_mesh("fence")
	assert_is_not_null(fence)
	var fence_mats := _material_names(fence)
	assert_true(fence_mats.has("wood") and fence_mats.has("wood_dark") and fence_mats.has("wood_light"), "fence should include wood materials")

	var dead_tree := _load_mesh("dead_tree")
	assert_is_not_null(dead_tree)
	var dead_tree_mats := _material_names(dead_tree)
	assert_true(dead_tree_mats.has("charred") and dead_tree_mats.has("bark"), "dead_tree should include charred bark materials")

	var ruin := _load_mesh("ruin_wall")
	assert_is_not_null(ruin)
	var ruin_mats := _material_names(ruin)
	assert_true(ruin_mats.has("brick") and ruin_mats.has("brick_dark") and ruin_mats.has("plaster_dark") and ruin_mats.has("charred"), "ruin_wall should include brick and plaster materials")


func test_realism_models_import_with_texture_coords_and_materials() -> void:
	var expected := {
		"barn": ["wood_dark", "roof", "straw", "stone"],
		"chapel": ["plaster", "stone_dark", "roof", "roof_dark", "charred"],
		"haystack": ["straw", "straw_dark", "bark"],
		"well": ["stone", "stone_dark", "wood_dark", "roof"],
		"cart": ["wood", "wood_dark", "canvas", "straw", "steel_dark"],
		"telegraph_pole": ["bark", "wood_dark", "glass_dark", "steel_dark"],
		"tank_trap": ["steel_dark", "metal_rust"],
		"barbed_wire": ["wood", "wood_dark", "steel_dark"],
		"artillery": ["steel_dark", "steel", "metal_rust", "wood_dark", "brass"],
		"wrecked_truck": ["metal_rust", "charred", "steel_dark"],
		"bush": ["pine", "pine_dark", "bark", "moss"],
		"hedgerow": ["earth", "earth_dark", "pine", "pine_dark"],
		"rubble_pile": ["brick", "brick_dark", "plaster_dark", "charred"],
		"grass_tuft": ["grass", "straw", "straw_dark"],
		"stone_wall": ["stone", "stone_dark", "rock", "moss"],
	}
	for model_name in expected.keys():
		var mesh := _load_mesh(str(model_name))
		assert_is_not_null(mesh, "realism model did not import: %s" % str(model_name))
		if mesh == null:
			continue
		var mats := _material_names(mesh)
		for mat in expected[model_name]:
			assert_true(mats.has(str(mat)), "%s should include material %s" % [str(model_name), str(mat)])
		var obj_text := FileAccess.get_file_as_string(MODEL_DIR + str(model_name) + ".obj")
		assert_true(obj_text.contains("\nvt "), "%s should include texture coordinates" % str(model_name))
		if obj_text.contains("\nvt "):
			var face_line := ""
			for line in obj_text.split("\n"):
				if line.begins_with("f "):
					face_line = line
					break
			assert_true(face_line.contains("/"), "%s faces should reference vt/vn indices" % str(model_name))


func test_mission_map_layout_is_expanded_and_spread_out() -> void:
	assert_greater(MissionScript.MAP_HALF_EXTENT, 40.0, "playable map should be much larger than the original 30m box")
	var playable := MissionScript.MAP_HALF_EXTENT - 2.0
	for pos in MissionScript.PLAYER_SPAWN_POSITIONS:
		assert_true(absf(pos.x) < playable and absf(pos.z) < playable, "player spawn out of bounds: %s" % str(pos))
	for pos in MissionScript.OBJECTIVE_POSITIONS:
		assert_true(absf(pos.x) < playable and absf(pos.z) < playable, "objective out of bounds: %s" % str(pos))
	for pos in MissionScript.ENEMY_SPAWN_POSITIONS:
		assert_true(absf(pos.x) < playable and absf(pos.z) < playable, "enemy spawn out of bounds: %s" % str(pos))
	for pos in MissionScript.REINFORCEMENT_SPAWN_POSITIONS:
		assert_true(absf(pos.x) < playable and absf(pos.z) < playable, "reinforcement spawn out of bounds: %s" % str(pos))
	var extract: Vector3 = MissionScript.EXTRACTION_POSITION
	assert_true(absf(extract.x) < playable and absf(extract.z) < playable, "extraction out of bounds")
	var p0: Vector3 = MissionScript.OBJECTIVE_POSITIONS[0]
	var p1: Vector3 = MissionScript.OBJECTIVE_POSITIONS[1]
	var p2: Vector3 = MissionScript.OBJECTIVE_POSITIONS[2]
	assert_greater(p0.distance_to(p1), 30.0, "objectives should be spread across the map")
	assert_greater(p1.distance_to(p2), 30.0, "objectives should be spread across the map")
	assert_greater(p0.distance_to(extract), 30.0, "extraction should be a real trek from the first objective")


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
				# Ground slab and perimeter walls are intentionally excluded.
				continue
			var local := body.transform.affine_inverse() * flat_point - col.position
			if absf(local.x) <= half.x + radius and absf(local.z) <= half.z + radius:
				return false
	return true


func test_mission_world_builds_environment_and_treeline() -> void:
	var mission: Variant = _new_mission()
	mission._build_world()
	var has_environment := false
	var has_treeline := false
	var static_bodies := 0
	var lights := 0
	for child in mission.get_children():
		if child is WorldEnvironment:
			has_environment = true
		elif child is MultiMeshInstance3D:
			has_treeline = true
		elif child is StaticBody3D:
			static_bodies += 1
		elif child is OmniLight3D:
			lights += 1
	assert_true(has_environment, "world should include a WorldEnvironment")
	assert_true(has_treeline, "world should include a MultiMesh tree line")
	assert_greater(static_bodies, 80, "world should contain varied cover and landmarks")
	assert_greater(lights, 3, "world should include local landmark lights")
	for pos in MissionScript.PLAYER_SPAWN_POSITIONS:
		assert_true(_static_point_clear(mission, pos, 0.6), "player spawn blocked by prop: %s" % str(pos))
	for pos in MissionScript.OBJECTIVE_POSITIONS:
		assert_true(_static_point_clear(mission, pos, 0.8), "objective area blocked by prop: %s" % str(pos))
	assert_true(_static_point_clear(mission, MissionScript.EXTRACTION_POSITION, 1.0), "extraction pad blocked by prop")
	for pos in MissionScript.ENEMY_SPAWN_POSITIONS:
		assert_true(_static_point_clear(mission, pos, 0.55), "enemy spawn blocked by prop: %s" % str(pos))
	for pos in MissionScript.REINFORCEMENT_SPAWN_POSITIONS:
		assert_true(_static_point_clear(mission, pos, 0.55), "reinforcement spawn blocked by prop: %s" % str(pos))
	mission.free()


func test_content_weapon_ids_have_world_and_view_models() -> void:
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/data/weapons.json"))
	assert_greater(weapons.size(), 0, "weapons.json should not be empty")
	for weapon_id in weapons.keys():
		assert_true(_load_mesh(str(weapon_id)) != null, "missing world weapon model for %s" % str(weapon_id))
		assert_true(_load_mesh("view_" + str(weapon_id)) != null, "missing view weapon model for %s" % str(weapon_id))


func test_mission_model_lookup_and_weapon_mapping() -> void:
	var mission: Variant = _new_mission()
	assert_is_not_null(mission)
	assert_is_not_null(mission._model_mesh("crate"), "crate model should resolve")
	assert_is_null(mission._model_mesh("missing_model"), "missing model should return null fallback")
	assert_is_null(mission._model_mesh(""), "empty model name should return null fallback")
	assert_eq(mission._weapon_model_name("rifle_m24"), "view_rifle_m24")
	assert_eq(mission._weapon_model_name("pistol_1911"), "view_pistol_1911")
	assert_eq(mission._weapon_model_name("mg_browning"), "view_mg_browning")
	assert_eq(mission._weapon_model_name("shotgun_12ga"), "view_shotgun_12ga")
	assert_eq(mission._weapon_model_name("rifle_30cal"), "view_rifle_30cal")
	assert_eq(mission._weapon_model_name("unknown_weapon"), "")
	assert_eq(mission._weapon_gun_model_name("pistol_1911"), "pistol_1911")
	assert_eq(mission._weapon_gun_model_name("unknown_weapon"), "rifle_m24")
	assert_eq(mission._character_style_for_enemy("german_sergeant"), "officer")
	assert_eq(mission._character_style_for_enemy("german_soldier"), "enemy")
	assert_eq(mission._enemy_gun_model_id("german_machine_gunner"), "mg_browning")
	assert_eq(mission._enemy_gun_model_id("german_soldier"), "rifle_30cal")
	mission.free()


func test_mission_weapon_view_uses_view_model_and_keeps_fallback() -> void:
	var mission: Variant = _new_mission()
	var camera := Camera3D.new()
	mission.add_child(camera)
	mission._camera = camera

	mission._weapon_id = "rifle_m24"
	mission._build_weapon_view()
	assert_is_not_null(mission._weapon_holder)
	assert_is_not_null(mission._weapon_mesh)
	assert_greater(mission._weapon_mesh.mesh.get_surface_count(), 1, "view model should use multi-material mesh")
	assert_is_null(mission._weapon_mag, "imported view model bakes the magazine")
	assert_is_not_null(mission._muzzle_flash)
	assert_false(mission._muzzle_flash.visible)

	mission._weapon_holder.free()
	mission._weapon_holder = null
	mission._weapon_mesh = null
	mission._weapon_id = "unknown_weapon"
	mission._build_weapon_view()
	assert_is_not_null(mission._weapon_mesh)
	assert_true(mission._weapon_mesh.mesh is BoxMesh, "unknown weapon should fall back to primitive box")
	assert_is_not_null(mission._weapon_mag, "primitive fallback keeps a separate magazine")
	assert_is_not_null(mission._muzzle_flash)
	mission.free()


func test_mission_character_and_prop_fallbacks() -> void:
	var mission: Variant = _new_mission()
	var character: Dictionary = mission._build_character_visual(mission, "enemy", "german_machine_gunner", false)
	assert_true(bool(character.get("use_models", false)), "enemy character should use imported models")
	assert_greater((character.get("legs", []) as Array).size(), 1, "character should have two legs")
	assert_greater((character.get("arms", []) as Array).size(), 1, "character should have two arms")
	var gun := character.get("gun") as Node3D
	assert_is_not_null(gun, "character should carry a gun")
	if gun != null:
		assert_eq(gun.rotation_degrees.y, 180.0, "humanoid gun must be rotated so muzzle faces +Z")
	var gun_mesh := (character.get("gun_mesh") as Mesh)
	assert_is_not_null(gun_mesh, "character gun should use imported model")
	if gun_mesh != null:
		assert_greater(gun_mesh.get_surface_count(), 0)

	var prop: StaticBody3D = mission._add_prop("crate", Vector3(1, 0, 1), Vector3(1.2, 1.0, 1.0), 15.0)
	assert_is_not_null(prop)
	assert_greater(prop.get_child_count(), 1, "model prop should include mesh and collision")
	var mesh_inst := prop.get_child(0) as MeshInstance3D
	assert_is_not_null(mesh_inst)
	if mesh_inst != null:
		assert_true(mesh_inst.mesh is ArrayMesh, "prop should use imported ArrayMesh")
		assert_is_null(mesh_inst.material_override, "prop should keep embedded materials")

	var fallback: StaticBody3D = mission._add_prop("missing_prop", Vector3(0, 0, 0), Vector3(2.0, 1.0, 2.0))
	assert_is_not_null(fallback)
	var fallback_mesh := fallback.get_child(0) as MeshInstance3D
	assert_is_not_null(fallback_mesh)
	if fallback_mesh != null:
		assert_true(fallback_mesh.mesh is BoxMesh, "missing prop model should fall back to box")
	var fallback_col := fallback.get_child(1) as CollisionShape3D
	assert_is_not_null(fallback_col)
	if fallback_col != null:
		assert_true(fallback_col.shape is BoxShape3D)
	mission.free()


func _face_count(model_name: String) -> int:
	var obj_text := FileAccess.get_file_as_string(MODEL_DIR + model_name + ".obj")
	var count := 0
	for line in obj_text.split("\n"):
		if line.begins_with("f "):
			count += 1
	return count


func test_detailed_models_have_enriched_materials_and_triangle_density() -> void:
	var expected_materials := {
		"village_house": ["stone", "stone_dark", "wood", "metal_rust", "moss", "grass", "lens_amber"],
		"chapel": ["brass", "wood", "wood_dark", "brick", "rock", "moss", "lens_amber"],
		"barn": ["brick_dark", "bark", "metal_rust", "steel", "straw_dark"],
		"bunker": ["moss", "grass", "charred", "canvas_dark", "rock"],
		"hut": ["stone", "bark", "brick", "metal_rust", "sandbag", "roof"],
		"artillery": ["glass_dark", "cloth_olive", "cloth_white", "earth", "sandbag"],
		"wrecked_truck": ["glass_dark", "brass", "grass", "wood_dark"],
		"rifle_m24": ["wood_light", "wood_dark", "steel_light", "brass", "leather"],
		"mg_browning": ["barrel_green", "metal_rust", "brass", "gear_dark", "canvas"],
		"soldier_enemy": ["brass", "cloth_white", "helmet_rim", "skin_dark", "charred"],
	}
	for model_name in expected_materials.keys():
		var mesh := _load_mesh(str(model_name))
		assert_is_not_null(mesh, "detailed model did not import: %s" % str(model_name))
		if mesh == null:
			continue
		var mats := _material_names(mesh)
		for mat in expected_materials[model_name]:
			assert_true(mats.has(str(mat)), "%s should include detail material %s" % [str(model_name), str(mat)])
	var minimum_faces := {
		"rifle_m24": 900,
		"mg_browning": 2500,
		"view_rifle_m24": 3000,
		"soldier_enemy": 9000,
		"crate": 1300,
		"village_house": 6000,
		"chapel": 9000,
		"barn": 8000,
		"bunker": 3500,
		"trench": 5500,
		"artillery": 6000,
		"wrecked_truck": 4000,
		"well": 2500,
		"stone_wall": 1500,
	}
	for model_name in minimum_faces.keys():
		var faces := _face_count(str(model_name))
		assert_greater(faces, int(minimum_faces[model_name]) - 1, "model lost geometry detail: %s" % str(model_name))


func test_detailed_models_preserve_scale_and_character_bounds() -> void:
	var house := _load_mesh("village_house")
	assert_is_not_null(house)
	if house != null:
		var hb := house.get_aabb().size
		assert_greater(hb.x, 5.0)
		assert_greater(hb.y, 4.5)
		assert_greater(hb.z, 4.0)
	var chapel := _load_mesh("chapel")
	assert_is_not_null(chapel)
	if chapel != null:
		var cb := chapel.get_aabb().size
		assert_greater(cb.x, 4.8)
		assert_greater(cb.y, 10.0)
		assert_greater(cb.z, 8.5)
	var artillery := _load_mesh("artillery")
	assert_is_not_null(artillery)
	if artillery != null:
		var ab := artillery.get_aabb().size
		assert_greater(ab.x, 3.0)
		assert_greater(ab.z, 4.0)
	var soldier := _load_mesh("soldier_enemy")
	assert_is_not_null(soldier)
	if soldier != null:
		var sb := soldier.get_aabb().size
		assert_greater(sb.y, 1.5)
		assert_greater(sb.z, 1.0)


func test_companion_pbr_detail_textures_exist_and_import() -> void:
	for base in DETAILED_TEXTURE_BASES:
		var base_path := TEXTURE_DIR + base + ".png"
		assert_true(ResourceLoader.exists(base_path), "missing base texture: %s" % base)
		var base_res = load(base_path)
		assert_true(base_res is Texture2D, "base texture did not import: %s" % base)
		if not (base_res is Texture2D):
			continue
		var base_tex := base_res as Texture2D
		var companions: Array[String] = ["_n", "_r"]
		if DETAILED_AO_TEXTURES.has(base):
			companions.append("_ao")
		if DETAILED_METAL_TEXTURES.has(base):
			companions.append("_m")
		for suffix in companions:
			var path := TEXTURE_DIR + base + suffix + ".png"
			assert_true(ResourceLoader.exists(path), "missing companion texture: %s%s" % [base, suffix])
			var res = load(path)
			assert_true(res is Texture2D, "companion texture did not import: %s%s" % [base, suffix])
			if res is Texture2D:
				var tex := res as Texture2D
				assert_eq(tex.get_width(), base_tex.get_width(), "companion width mismatch: %s%s" % [base, suffix])
				assert_eq(tex.get_height(), base_tex.get_height(), "companion height mismatch: %s%s" % [base, suffix])
	var sky_res = load(TEXTURE_DIR + "sky_overcast.png")
	assert_true(sky_res is Texture2D)
	if sky_res is Texture2D:
		var sky := sky_res as Texture2D
		assert_greater_equal(sky.get_width(), 1024)
		assert_eq(sky.get_width(), sky.get_height() * 2)
	var smoke_res = load(TEXTURE_DIR + "smoke_puff.png")
	assert_true(smoke_res is Texture2D)
	if smoke_res is Texture2D:
		var smoke := smoke_res as Texture2D
		assert_greater_equal(smoke.get_width(), 128)
	_check_mission_texture_helpers()


func _check_mission_texture_helpers() -> void:
	var mission: Variant = _new_mission()
	assert_is_not_null(mission._load_texture("ground_grass_r"), "mission helper should load roughness map")
	assert_is_not_null(mission._load_texture("brick_ao"), "mission helper should load AO map")
	assert_is_not_null(mission._load_texture("metal_m"), "mission helper should load metallic map")
	assert_is_not_null(mission._load_texture("sky_overcast"), "mission helper should load sky panorama")
	mission.free()
