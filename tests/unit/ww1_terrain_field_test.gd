extends "res://tests/framework/test_case.gd"

## Runtime terrain field parity, collision helpers and pocket kit symmetry tests.
## Reads committed Python-compiled pocket fixtures under game/assets/eras/ww1/pocket/.

const POCKET_DIR := "res://game/assets/eras/ww1/pocket"
const FIXTURES_PATH := POCKET_DIR + "/pocket.fixtures.json"
const KIT_PATH := POCKET_DIR + "/pocket_kit.json"
const META_PATH := POCKET_DIR + "/pocket.meta.json"
const WORLD_SCRIPT := "res://game/src/ui/ww1_pocket_world.gd"
const LAB_SCENE := "res://lookdev/pocket_world/pocket_world_lab.tscn"
const LAB_SCRIPT := "res://lookdev/pocket_world/pocket_world_lab.gd"
const SIDE_BRITISH := "british_commonwealth"
const SIDE_GERMAN := "german_empire"

var _field: WW1TerrainField
var _fixtures: Dictionary = {}


func before_each() -> void:
	if _field == null:
		_field = WW1TerrainField.new()
		var err: int = _field.load_from_dir(POCKET_DIR)
		assert_eq(err, OK, "pocket terrain field should load")
	if _fixtures.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES_PATH))
		if parsed is Dictionary:
			_fixtures = parsed as Dictionary


func test_fixture_parity_height_terrain_strip_ground_and_slope() -> void:
	assert_true(_field.is_loaded(), "field loaded")
	assert_true(_field.triangle_count() > 30000, "strip mesh triangle count")
	assert_eq(str(_fixtures.get("schema", "")), "janus-ww1-pocket-fixtures-v1")
	var samples: Array = _fixtures["samples"] as Array
	assert_greater_equal(samples.size(), 300)
	var worst := {"height": 0.0, "terrain": 0.0, "strip": 0.0, "ground": 0.0, "slope": 0.0}
	var saw_strip := false
	var saw_terrain := false
	for sample_variant in samples:
		var sample: Dictionary = sample_variant as Dictionary
		var x: float = float(sample["x"])
		var z: float = float(sample["z"])
		var dh: float = absf(_field.height_at(x, z) - float(sample["height"]))
		var dt: float = absf(_field.terrain_mesh_height(x, z) - float(sample["terrain"]))
		var ds: float = 0.0
		if sample["strip"] == null:
			assert_true(is_nan(_field.strip_height(x, z)), "expected terrain-only sample at %s,%s" % [str(x), str(z)])
			saw_terrain = true
		else:
			var sh: float = _field.strip_height(x, z)
			assert_false(is_nan(sh), "expected strip sample at %s,%s" % [str(x), str(z)])
			ds = absf(sh - float(sample["strip"]))
			saw_strip = true
		var dg: float = absf(_field.ground_height(x, z) - float(sample["ground"]))
		var dslope: float = absf(_field.slope_deg(x, z) - float(sample["slope_deg"]))
		assert_true(
			dh <= 0.003 and dt <= 0.003 and ds <= 0.004 and dg <= 0.004 and dslope <= 0.08,
			"fixture mismatch at %s,%s: %s" % [str(x), str(z), str([dh, dt, ds, dg, dslope])]
		)
		worst["height"] = maxf(float(worst["height"]), dh)
		worst["terrain"] = maxf(float(worst["terrain"]), dt)
		worst["strip"] = maxf(float(worst["strip"]), ds)
		worst["ground"] = maxf(float(worst["ground"]), dg)
		worst["slope"] = maxf(float(worst["slope"]), dslope)
		var expected_source: String = "strip" if sample["strip"] != null else "terrain"
		assert_eq(_field.ground_source(x, z), expected_source)
	assert_true(saw_strip and saw_terrain, "fixtures cover strip and terrain samples")
	assert_true(float(worst["height"]) <= 0.003)
	assert_true(float(worst["ground"]) <= 0.004)


func test_normals_floor_info_and_mirror_helpers() -> void:
	for sample_variant in _fixtures["samples"] as Array:
		var sample: Dictionary = sample_variant as Dictionary
		if str(sample["kind"]) == "anchor":
			var x: float = float(sample["x"])
			var z: float = float(sample["z"])
			var info: Dictionary = _field.floor_info(x, z)
			assert_true(is_equal_approx(float(info["height"]), _field.ground_height(x, z)))
			var normal: Vector3 = info["normal"] as Vector3
			assert_in_delta(normal.length(), 1.0, 0.002)
			assert_true(normal.y > 0.0)
			assert_eq(str(info["source"]), _field.ground_source(x, z))
			assert_greater_equal(float(info["angle_deg"]), 0.0)
			break
	var p := Vector3(12.5, 3.25, -77.5)
	var mirrored: Vector3 = WW1TerrainField.mirror_point(p)
	assert_in_delta(mirrored.x, -p.x, 1e-6)
	assert_in_delta(mirrored.y, p.y, 1e-6)
	assert_in_delta(mirrored.z, -p.z, 1e-6)
	assert_in_delta(WW1TerrainField.mirror_yaw_deg(12.0), 192.0, 1e-6)
	assert_in_delta(WW1TerrainField.mirror_yaw_deg(200.0), 20.0, 1e-6)
	assert_in_delta(WW1TerrainField.mirror_yaw_deg(-90.0), 90.0, 1e-6)
	assert_eq(WW1TerrainField.view_yaw_deg_for_side(SIDE_BRITISH), 0.0)
	assert_eq(WW1TerrainField.view_yaw_deg_for_side(SIDE_GERMAN), 180.0)
	assert_eq(WW1TerrainField.CAPSULE_RADIUS_M, 0.4)
	assert_eq(WW1TerrainField.FLOOR_SNAP_M, 0.35)
	assert_eq(WW1TerrainField.MAX_FLOOR_ANGLE_DEG, 46.0)


func test_capsule_standability_on_trench_floors_and_chunk_heightmap() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(META_PATH)) as Dictionary
	var anchors: Array = meta["anchors"] as Array
	assert_greater_equal(anchors.size(), 40)
	var tested: int = 0
	for anchor_variant in anchors:
		var anchor: Dictionary = anchor_variant as Dictionary
		if not bool(anchor.get("walkable", false)):
			continue
		if str(anchor.get("category", "")) not in ["trench_node", "spawn_lane", "dugout"]:
			continue
		var pos: Array = anchor["pos"] as Array
		var x: float = float(pos[0])
		var z: float = float(pos[2])
		assert_eq(str(anchor.get("ground_source", "")), "strip")
		assert_true(_field.capsule_standable(x, z), "anchor %s should be capsule standable" % str(anchor["id"]))
		assert_true(_field.slope_deg(x, z) <= 46.05)
		tested += 1
	assert_greater_equal(tested, 24)

	var chunk: Dictionary = _field.build_chunk_heightmap(2, 3)
	assert_eq(int(chunk["width"]), 65)
	assert_eq(int(chunk["depth"]), 65)
	assert_in_delta(float(chunk["cell_m"]), 1.0, 1e-6)
	assert_in_delta(float(chunk["chunk_m"]), 64.0, 1e-6)
	var origin: Vector3 = chunk["origin"] as Vector3
	assert_in_delta(origin.x, 0.0, 1e-6)
	assert_in_delta(origin.z, 32.0, 1e-6)
	var heights: PackedFloat32Array = chunk["heights"] as PackedFloat32Array
	assert_eq(heights.size(), 65 * 65)
	for j in range(0, 65, 8):
		for i in range(0, 65, 8):
			var hx: float = origin.x + float(i)
			var hz: float = origin.z + float(j)
			assert_in_delta(heights[j * 65 + i], _field.ground_height(hx, hz), 1e-4)

	var bad_field: WW1TerrainField = WW1TerrainField.new()
	assert_false(bad_field.is_loaded())
	assert_eq(bad_field.configure(PackedByteArray([1, 2, 3]), PackedByteArray()), ERR_INVALID_DATA)
	var height_bytes: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "/pocket.height16.bin")
	var bad_strip: PackedByteArray = "NOPE".to_ascii_buffer()
	bad_strip.resize(16)
	assert_eq(bad_field.configure(height_bytes, bad_strip), ERR_INVALID_DATA)


func test_committed_kit_layout_is_symmetric_and_grounded() -> void:
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(KIT_PATH)) as Dictionary
	assert_eq(str(kit["schema"]), "janus-ww1-pocket-kit-v1")
	var instances: Array = kit["instances"] as Array
	assert_eq(instances.size(), int(kit["instance_count"]))
	assert_less_equal(instances.size(), 8000)
	assert_eq((kit["module_counts"] as Dictionary).size(), 40)
	var side_counts: Dictionary = kit["side_counts"] as Dictionary
	assert_eq(int(side_counts[SIDE_BRITISH]), int(side_counts[SIDE_GERMAN]))
	assert_eq(int(side_counts[SIDE_BRITISH]), 489)

	var british: Array = []
	var german: Array = []
	for inst_variant in instances:
		var inst: Dictionary = inst_variant as Dictionary
		if str(inst["side"]) == SIDE_BRITISH:
			british.append(inst)
		elif str(inst["side"]) == SIDE_GERMAN:
			german.append(inst)
	assert_eq(british.size(), german.size())
	assert_eq(british.size(), 489)

	var german_index: Dictionary = {}
	for g_variant in german:
		var g: Dictionary = g_variant as Dictionary
		var gp: Array = g["p"] as Array
		var gkey: String = (
			"%s|%d|%d"
			% [
				str(g["m"]),
				int(round(-float(gp[0]) * 20.0)),
				int(round(-float(gp[2]) * 20.0)),
			]
		)
		if not german_index.has(gkey):
			german_index[gkey] = []
		(german_index[gkey] as Array).append(g)

	var unmatched: int = 0
	for b_variant in british:
		var b: Dictionary = b_variant as Dictionary
		var bp: Array = b["p"] as Array
		var b_basis: Array = b["b"] as Array
		var expected: Array = [
			-float(b_basis[0]),
			float(b_basis[1]),
			-float(b_basis[2]),
			-float(b_basis[3]),
			float(b_basis[4]),
			-float(b_basis[5]),
			-float(b_basis[6]),
			float(b_basis[7]),
			-float(b_basis[8]),
		]
		var key: String = "%s|%d|%d" % [str(b["m"]), int(round(float(bp[0]) * 20.0)), int(round(float(bp[2]) * 20.0))]
		var matched: bool = false
		if german_index.has(key):
			for c_variant in german_index[key] as Array:
				var c: Dictionary = c_variant as Dictionary
				var cp: Array = c["p"] as Array
				if absf(float(cp[1]) - float(bp[1])) > 0.6:
					continue
				var cb: Array = c["b"] as Array
				var close: bool = true
				for k in range(9):
					if absf(float(cb[k]) - float(expected[k])) > 0.004:
						close = false
						break
				if close:
					matched = true
					break
		if not matched:
			unmatched += 1
	assert_eq(unmatched, 0, "every British kit instance needs a 180-degree German twin")

	for inst_variant in instances:
		var inst: Dictionary = inst_variant as Dictionary
		var p: Array = inst["p"] as Array
		var ground: float = _field.ground_height(float(p[0]), float(p[2]))
		assert_true(not is_nan(ground) and is_finite(ground), "ground finite for %s" % str(inst["m"]))
	assert_eq((kit["traversal_anchors"] as Array).size(), 18)
	assert_eq((kit["wire_gaps"] as Array).size(), 2)


func test_world_script_and_lookdev_lab_scene_exist() -> void:
	assert_true(ResourceLoader.exists(WORLD_SCRIPT))
	assert_true(ResourceLoader.exists(LAB_SCENE))
	assert_true(ResourceLoader.exists(LAB_SCRIPT))
	var world_script: Script = load(WORLD_SCRIPT) as Script
	assert_is_not_null(world_script)
	var world: Node3D = world_script.new() as Node3D
	assert_is_not_null(world)
	assert_true(world.has_method("build_async"))
	assert_true(world.has_method("ground_height"))
	assert_in_delta(world_script.get("PATCH_MIN").x, -128.0, 1e-6)
	assert_in_delta(world_script.get("PATCH_MIN").y, -160.0, 1e-6)
	assert_in_delta(world_script.get("PATCH_EXTENT").x, 256.0, 1e-6)
	assert_in_delta(world_script.get("PATCH_EXTENT").y, 320.0, 1e-6)
	var packed: PackedScene = load(LAB_SCENE) as PackedScene
	assert_is_not_null(packed)
	world.free()
