extends "res://tests/framework/test_case.gd"

## Headless deterministic contract tests for playtest-3: real projectile
## ballistics profile/motion/collision rules, kit segment blocking, safe rear
## spawn + extraction rules, ambient rear NPC contract and standards/data sync.

const STANDARDS_PATH := "res://docs/design/ww1_standards.json"
const WEAPONS_PATH := "res://game/data/weapons.json"
const MISSIONS_PATH := "res://game/data/eras/ww1/missions_ww1.json"
const SECTOR_PATH := "res://game/data/eras/ww1/sector_ancre_juniper.json"
const MISSION_SCRIPT := "res://game/src/ui/trench_mission.gd"
const FX_SCRIPT := "res://game/src/ui/trench_fx.gd"
const AMBIENT_SCRIPT := "res://game/src/ui/ambient_battle.gd"
const BALLISTICS_SCRIPT := "res://game/src/rules/ww1_ballistics_rules.gd"


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object at %s" % path)
	return parsed as Dictionary if parsed is Dictionary else {}


func test_ballistic_profiles_travel_drop_and_parity_with_weapons_json() -> void:
	var weapons: Dictionary = _json(WEAPONS_PATH)
	for wid in ["smle_no1_mk3", "gewehr_98", "webley_mk6", "luger_p08", "lewis_gun", "mg08_15"]:
		var profile: Dictionary = WW1BallisticsRules.weapon_ballistics(wid)
		var w: Dictionary = weapons[wid] as Dictionary
		assert_in_delta(float(profile["muzzle_velocity_mps"]), float(w["bullet_speed"]), 1e-6)
		assert_in_delta(float(profile["drag_per_second"]), float(w["bullet_drag"]), 1e-6)
		assert_in_delta(float(profile["gravity_mps2"]), float(w["bullet_gravity"]), 1e-6)
		assert_in_delta(float(profile["projectile_lifetime_s"]), float(w["projectile_lifetime"]), 1e-6)
		assert_in_delta(float(profile["projectile_range_m"]), float(w["projectile_range"]), 1e-6)
		assert_in_delta(float(profile["zero_range_m"]), float(w["zero_range_m"]), 1e-6)
	var smle: Dictionary = WW1BallisticsRules.weapon_ballistics("smle_no1_mk3")
	var g98: Dictionary = WW1BallisticsRules.weapon_ballistics("gewehr_98")
	var t_smle: float = float(WW1BallisticsRules.time_of_flight(100.0, float(smle["muzzle_velocity_mps"]), float(smle["drag_per_second"])))
	var t_g98: float = float(WW1BallisticsRules.time_of_flight(100.0, float(g98["muzzle_velocity_mps"]), float(g98["drag_per_second"])))
	assert_true(t_smle >= 0.12 and t_smle <= 0.15, "100 m SMLE flight %.4f s" % t_smle)
	assert_true(t_g98 >= 0.10 and t_g98 <= 0.14, "100 m G98 flight %.4f s" % t_g98)
	var drop150: float = float(WW1BallisticsRules.drop_at_distance(150.0, float(smle["muzzle_velocity_mps"]), float(smle["gravity_mps2"]), float(smle["drag_per_second"])))
	var drop300: float = float(WW1BallisticsRules.drop_at_distance(300.0, float(smle["muzzle_velocity_mps"]), float(smle["gravity_mps2"]), float(smle["drag_per_second"])))
	assert_greater(drop150, 0.15)
	assert_greater(drop300, drop150 * 3.0)
	var webley: Dictionary = WW1BallisticsRules.weapon_ballistics("webley_mk6")
	var pistol_drop: float = float(WW1BallisticsRules.drop_at_distance(50.0, float(webley["muzzle_velocity_mps"]), float(webley["gravity_mps2"]), float(webley["drag_per_second"])))
	var rifle_drop: float = float(WW1BallisticsRules.drop_at_distance(50.0, float(smle["muzzle_velocity_mps"]), float(smle["gravity_mps2"]), float(smle["drag_per_second"])))
	assert_greater(pistol_drop, rifle_drop * 8.0, "pistol drops far more than a rifle at 50 m")
	assert_true(WW1BallisticsRules.time_of_flight(100.0, 0.0) == null)
	assert_true(WW1BallisticsRules.time_of_flight(0.0, 0.0) == 0.0)
	assert_true(WW1BallisticsRules.time_of_flight(100.0, 100.0, 2.0) == null)


func test_ballistic_motion_substeps_collisions_and_dispersion() -> void:
	var launched_vel: Vector3 = WW1BallisticsRules.initial_velocity(Vector3(0.0, 0.0, -1.0), 744.0)
	assert_in_delta(launched_vel.z, -744.0, 1e-4)
	var zero: Dictionary = WW1BallisticsRules.advance_motion(Vector3.ZERO, Vector3(0.0, 0.0, -744.0), 0.0)
	assert_eq(zero["position"] as Vector3, Vector3.ZERO)
	var flat: Dictionary = WW1BallisticsRules.advance_motion(Vector3.ZERO, Vector3(10.0, 0.0, 0.0), 0.5, 9.81, 0.0)
	assert_in_delta((flat["position"] as Vector3).x, 5.0, 1e-5)
	var subs: Array = WW1BallisticsRules.substep_projectile(Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -744.0), 1.0 / 60.0, 9.81, 0.35)
	assert_true(subs.size() >= 2 and subs.size() <= WW1BallisticsRules.MAX_SUBSTEPS)
	assert_eq(WW1BallisticsRules.substep_count(Vector3.ZERO, 0.1), 1)
	assert_eq(WW1BallisticsRules.substep_count(Vector3(5000.0, 0.0, 0.0), 1.0), WW1BallisticsRules.MAX_SUBSTEPS)
	var sim: Dictionary = WW1BallisticsRules.simulate_trajectory(
		Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), "smle_no1_mk3", 0.05, 2.0, null, 0.0
	)
	assert_true(bool(sim["hit_ground"]))
	assert_in_delta((sim["end_position"] as Vector3).y, 0.0, 1e-4)
	var limited: Dictionary = WW1BallisticsRules.simulate_trajectory(
		Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), "smle_no1_mk3", 0.05, 2.0, 25.0, null
	)
	assert_in_delta(float(limited["distance"]), 25.0, 0.5)
	assert_false(bool(limited["hit_ground"]))
	var sphere_t: float = WW1BallisticsRules.segment_sphere_t(
		Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -20.0), Vector3(0.0, 1.0, -10.0), 0.5
	)
	assert_in_delta(sphere_t, 9.5 / 20.0, 1e-5)
	assert_eq(WW1BallisticsRules.segment_sphere_t(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -20.0), Vector3(0.0, 2.0, -10.0), 0.5), -1.0)
	var capsule_t: float = WW1BallisticsRules.segment_capsule_t(
		Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -20.0),
		Vector3(0.0, 0.2, -10.0), Vector3(0.0, 1.6, -10.0), 0.32
	)
	assert_in_delta(capsule_t, 9.68 / 20.0, 1e-5)
	assert_eq(
		WW1BallisticsRules.segment_capsule_t(
			Vector3(0.0, 2.5, 0.0), Vector3(0.0, 2.5, -20.0),
			Vector3(0.0, 0.2, -10.0), Vector3(0.0, 1.6, -10.0), 0.32
		), -1.0
	)
	var d1: Vector3 = WW1BallisticsRules.disperse_direction(Vector3(0.0, 0.0, -1.0), 2.0, 0.4, 0.7)
	var d2: Vector3 = WW1BallisticsRules.disperse_direction(Vector3(0.0, 0.0, -1.0), 2.0, 0.4, 0.7)
	assert_in_delta(d1.x, d2.x, 1e-9)
	assert_in_delta(d1.length(), 1.0, 1e-5)
	assert_true(WW1BallisticsRules.disperse_direction(Vector3(0.0, 0.0, -1.0), 0.0, 0.5, 0.5).is_equal_approx(Vector3(0.0, 0.0, -1.0)))


func test_kit_collider_segment_blocks_bullets() -> void:
	var manifest: Dictionary = {
		"modules": [
			{
				"id": "parapet_box",
				"colliders": [{"shape": "box", "size": [4.0, 1.2, 0.6], "center": [0.0, 0.6, 0.0]}],
			},
		]
	}
	var layout: Dictionary = {
		"instances": [
			{"m": "parapet_box", "p": [0.0, 0.0, 0.0], "b": [1, 0, 0, 0, 1, 0, 0, 0, 1]},
		]
	}
	var cols: WW1KitColliders = WW1KitColliders.new()
	assert_eq(cols.load_from_data(layout, manifest), 1)
	var hit_t: float = cols.segment_blocked_t(Vector3(0.0, 0.6, 10.0), Vector3(0.0, 0.6, -10.0), 0.015)
	assert_in_delta(hit_t, 9.7 / 20.0, 0.02)
	assert_eq(cols.segment_blocked_t(Vector3(0.0, 2.5, 10.0), Vector3(0.0, 2.5, -10.0), 0.015), -1.0)
	assert_eq(cols.segment_blocked_t(Vector3(20.0, 0.6, 10.0), Vector3(20.0, 0.6, -10.0), 0.015), -1.0)
	var empty: WW1KitColliders = WW1KitColliders.new()
	assert_eq(empty.segment_blocked_t(Vector3.ZERO, Vector3(0.0, 0.0, -10.0)), -1.0)
	var far: WW1KitColliders = WW1KitColliders.new()
	var big_manifest: Dictionary = {
		"modules": [{"id": "big_box", "colliders": [{"shape": "box", "size": [1.0, 1.0, 1.0], "center": [0.0, 0.5, 0.0]}]}]
	}
	var big_layout: Dictionary = {
		"instances": [{"m": "big_box", "p": [0.0, 0.0, 0.0], "b": [1, 0, 0, 0, 1, 0, 0, 0, 1]}]
	}
	far.load_from_data(big_layout, big_manifest)
	assert_eq(far.segment_blocked_t(Vector3(-5000.0, 0.5, 0.0), Vector3(5000.0, 0.5, 0.0), 0.01), -1.0)


func test_spawn_extraction_rules_and_guidance_contract() -> void:
	var standards: Dictionary = _json(STANDARDS_PATH)
	var ball: Dictionary = standards["ballistics"] as Dictionary
	assert_eq(str(ball["model"]), "linear_drag_constant_gravity")
	assert_eq(int(ball["projectile_pool"]), 128)
	assert_eq(int(ball["projectile_trail_pool"]), 128)
	var zones: Dictionary = standards["mission_zones"] as Dictionary
	assert_eq(str(zones["spawn_anchor_role"]), "rear_staging")
	assert_eq(str(zones["extraction_anchor_role"]), "rear_staging")
	assert_true(bool(zones["extraction_required_for_victory"]))
	assert_eq(float(zones["extraction_radius_m"]), 9.0)
	var missions: Dictionary = _json(MISSIONS_PATH)["missions"] as Dictionary
	for mid in ["ww1_over_the_top", "ww1_stand_to"]:
		var mission: Dictionary = missions[mid] as Dictionary
		assert_eq(str(mission["spawn_role"]), "rear_staging")
		var ex: Dictionary = mission["extraction_anchor"] as Dictionary
		assert_eq(str(ex["role"]), "rear_staging")
		assert_eq(str(ex["side_selector"]), "own")
		assert_eq(float(ex["radius_m"]), 9.0)
	var sector_data: Dictionary = _json(SECTOR_PATH)
	for side in ["british_commonwealth", "german_empire"]:
		for mid in ["ww1_over_the_top", "ww1_stand_to"]:
			var state_v: Variant = WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), (missions[mid] as Dictionary).duplicate(true), side, 1916
			)
			assert_true(state_v is RefCounted)
			var state: RefCounted = state_v as RefCounted
			assert_eq((state.call("spawn_anchor") as Dictionary)["pos"] as Array, [0.0, 130.0])
			assert_eq((state.call("extraction_anchor") as Dictionary)["pos"] as Array, [0.0, 130.0])
			assert_eq(float((state.call("extraction_anchor") as Dictionary)["radius_m"]), 9.0)
			assert_false(bool(state.call("extraction_ready")))
			var early: Dictionary = state.call("complete_extraction")
			assert_false(bool(early["ok"]))
			assert_eq(str(early["reason"]), "not_in_relief")
	var Guidance = load("res://game/src/rules/ww1_guidance_rules.gd")
	assert_true(Guidance.briefing_summary("assault").contains("extraction"))
	assert_true(Guidance.briefing_summary("defense").contains("extraction"))
	assert_true(Guidance.briefing_route_text("assault").contains("rear staging"))
	var src: String = FileAccess.get_file_as_string(MISSION_SCRIPT)
	for token in [
		"PROJECTILE_POOL", "fire_projectile", "_update_projectiles", "_sweep_projectile_segment",
		"_sweep_terrain_t", "segment_blocked_t", "segment_capsule_t", "locate_hit_segment",
		"update_projectile_trails", "_update_extraction", "extraction_anchor", "complete_extraction",
		"_restore_projectiles_from_snapshot", "REACH THE EXTRACTION POINT", "IN EXTRACTION AREA",
	]:
		assert_true(src.contains(token), "mission source missing %s" % token)
	var fx_src: String = FileAccess.get_file_as_string(FX_SCRIPT)
	assert_true(fx_src.contains("MultiMesh"))
	assert_true(fx_src.contains("update_projectile_trails"))
	assert_true(fx_src.contains("PROJECTILE_TRAIL_POOL"))
	var ball_src: String = FileAccess.get_file_as_string(BALLISTICS_SCRIPT)
	assert_true(ball_src.contains("linear exponential drag") or ball_src.contains("linear exponential"))
	assert_true(ball_src.contains("MAX_SUBSTEP_TRAVEL_M"))
	var ambient_src: String = FileAccess.get_file_as_string(AMBIENT_SCRIPT)
	for token in ["REAR_FRIENDLY_ACTORS", "NML_ENEMY_ACTORS", "rear_safe", "loiter", "patrol", "stretcher_party"]:
		assert_true(ambient_src.contains(token), "ambient source missing %s" % token)
	assert_false(ambient_src.contains("take_damage"), "ambient battle must never damage the player")
