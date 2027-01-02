extends "res://tests/framework/test_case.gd"

## Deterministic WW1 kit collider/support proxy tests over the committed
## trench-kit manifest colliders + pocket_kit.json transforms.

const POCKET_DIR := "res://game/assets/eras/ww1/pocket"
const KIT_MANIFEST := "res://game/assets/eras/ww1/trench_kit/manifest.json"


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object at %s" % path)
	return parsed as Dictionary if parsed is Dictionary else {}


func _instance_by_module(kit: Dictionary, module_id: String) -> Dictionary:
	for inst_v in (kit.get("instances", []) as Array):
		var inst: Dictionary = inst_v as Dictionary
		if str(inst.get("m", "")) == module_id:
			return inst
	return {}


func test_committed_kit_colliders_load_and_skip_wire_ladders() -> void:
	var kit: Dictionary = _json(POCKET_DIR + "/pocket_kit.json")
	var manifest: Dictionary = _json(KIT_MANIFEST)
	var cols: WW1KitColliders = WW1KitColliders.new()
	var count: int = cols.load_from_data(kit, manifest)
	assert_greater(count, 300)
	assert_true(int(cols.counts()["skipped_instances"]) >= 200, "wire and ladder instances are owned by mission proxies/traversal")
	assert_eq(cols.collider_count, count)


func test_low_props_provide_step_support_and_tall_props_block() -> void:
	var kit: Dictionary = _json(POCKET_DIR + "/pocket_kit.json")
	var manifest: Dictionary = _json(KIT_MANIFEST)
	var cols: WW1KitColliders = WW1KitColliders.new()
	cols.load_from_data(kit, manifest)
	var field: WW1TerrainField = WW1TerrainField.new()
	assert_eq(field.load_from_dir(POCKET_DIR), OK)
	var duck: Dictionary = _instance_by_module(kit, "duckboard_2p4_a")
	assert_false(duck.is_empty())
	var dp: Array = duck["p"] as Array
	var ground_d: float = field.ground_height(float(dp[0]), float(dp[2]))
	var duck_top: float = cols.support_height(float(dp[0]), float(dp[2]), ground_d + 0.55, 0.22)
	assert_greater(duck_top, ground_d + 0.03, "duckboard raises support above mud")
	assert_less(duck_top, ground_d + 0.2, "duckboard stays a low step")

	var firestep: Dictionary = _instance_by_module(kit, "firestep_boards_3m")
	assert_false(firestep.is_empty())
	var fp: Array = firestep["p"] as Array
	var ground_f: float = field.ground_height(float(fp[0]), float(fp[2]))
	var step_top: float = cols.support_height(float(fp[0]), float(fp[2]), ground_f + 0.55, 0.22)
	assert_greater(step_top, ground_f + 0.2, "firestep boards are walkable support")
	assert_less(step_top, ground_f + 0.60, "firestep stays inside step-up reach")

	var crate: Dictionary = _instance_by_module(kit, "crate_ammo_a")
	assert_false(crate.is_empty())
	var cp: Array = crate["p"] as Array
	var ground_c: float = field.ground_height(float(cp[0]), float(cp[2]))
	var crate_top: float = cols.support_height(float(cp[0]), float(cp[2]), ground_c + 0.55, 0.22)
	assert_greater(crate_top, ground_c + 0.25, "crate top is standable/step-up support")
	assert_true(
		cols.overlaps_capsule(float(cp[0]), float(cp[2]), ground_c + 0.04, 1.5, 0.4),
		"crate blocks a capsule at floor height before stepping onto it"
	)
	assert_false(
		cols.overlaps_capsule(float(cp[0]), float(cp[2]), crate_top + 0.04, 1.5, 0.4),
		"capsule on top of the crate does not overlap it"
	)

	var revet: Dictionary = _instance_by_module(kit, "revet_timber_4m")
	assert_false(revet.is_empty())
	for col_v in (cols.get("_colliders") as Array):
		var col: Dictionary = col_v as Dictionary
		assert_false(
			str(col.get("module", "")).begins_with("revet_"),
			"revetment panels are owned by terrain wall collision, not kit proxies"
		)
		assert_false(
			str(col.get("module", "")).begins_with("wire_") or str(col.get("module", "")) == "trench_ladder_2p4m",
			"wire and ladder proxies are owned by mission/traversal"
		)


func test_synthetic_scaled_rotated_proxies_and_wire_skip() -> void:
	var manifest: Dictionary = {
		"modules": [
			{
				"id": "low_box",
				"colliders": [{"shape": "box", "size": [1.0, 0.5, 1.0], "center": [0.0, 0.25, 0.0]}],
			},
			{
				"id": "tall_box",
				"colliders": [{"shape": "box", "size": [1.0, 2.3, 1.0], "center": [0.0, 1.15, 0.0]}],
			},
			{
				"id": "wire_belt_straight_4m",
				"colliders": [{"shape": "box", "size": [4.0, 1.0, 0.4], "center": [0.0, 0.5, 0.0]}],
			},
		]
	}
	var layout: Dictionary = {
		"instances": [
			{"m": "low_box", "p": [0.0, 0.0, 0.0], "b": [1, 0, 0, 0, 1, 0, 0, 0, 1]},
			{
				"m": "tall_box",
				"p": [10.0, 0.0, 0.0],
				"b": [0.0, 0.0, -1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
			},
			{"m": "wire_belt_straight_4m", "p": [-10.0, 0.0, 0.0], "b": [1, 0, 0, 0, 1, 0, 0, 0, 1]},
		]
	}
	var cols: WW1KitColliders = WW1KitColliders.new()
	assert_eq(cols.load_from_data(layout, manifest), 2)
	assert_true(is_inf(cols.support_height(-10.0, 0.0, 2.0)) or cols.support_height(-10.0, 0.0, 2.0) < -1.0e17)
	assert_in_delta(cols.support_height(0.0, 0.0, 0.55, 0.2), 0.5, 1e-5)
	assert_true(cols.support_height(0.0, 0.0, 0.2, 0.2) < -1.0e17, "too high to step onto without jump")
	assert_true(cols.overlaps_capsule(0.0, 0.0, 0.04, 1.5, 0.4))
	assert_false(cols.overlaps_capsule(0.0, 0.0, 0.54, 1.5, 0.4))
	assert_true(cols.overlaps_capsule(10.0, 0.0, 0.04, 1.5, 0.4), "tall rotated box blocks")
	assert_true(cols.overlaps_capsule(10.35, 0.0, 0.04, 1.5, 0.4))
	assert_false(cols.overlaps_capsule(11.0, 0.0, 0.04, 1.5, 0.4))
