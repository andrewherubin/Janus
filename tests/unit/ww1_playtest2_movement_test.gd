extends "res://tests/framework/test_case.gd"

## Headless deterministic contract tests for the playtest-2 movement pass:
## 0.30 m capsule, fall damage curve, walkable upper level / ledge step-off,
## expanded hold/objective zones, exposed-target return fire and ambient
## battle data/standards/script contracts.

const SECTOR_PATH := "res://game/data/eras/ww1/sector_ancre_juniper.json"
const STANDARDS_PATH := "res://docs/design/ww1_standards.json"
const AMBIENT_SCRIPT := "res://game/src/ui/ambient_battle.gd"
const PLAYER_SCRIPT := "res://game/src/ui/trench_player.gd"
const MISSION_SCRIPT := "res://game/src/ui/trench_mission.gd"
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object at %s" % path)
	return parsed as Dictionary if parsed is Dictionary else {}


func test_capsule_and_fall_damage_curve() -> void:
	assert_eq(WW1MovementRules.CAPSULE_RADIUS_M, 0.3)
	assert_eq(WW1MovementRules.CAPSULE_DIAMETER_M, 0.6)
	assert_eq(WW1TerrainField.CAPSULE_RADIUS_M, 0.3)
	var profile: Dictionary = WW1MovementRules.capsule_profile()
	assert_in_delta(float(profile["radius_m"]), 0.3, 1e-6)
	assert_in_delta(float(profile["diameter_m"]), 0.6, 1e-6)
	assert_eq(WW1MovementRules.FALL_SAFE_HEIGHT_M, 1.8)
	assert_eq(WW1MovementRules.FALL_DAMAGE_PER_M, 14.0)
	assert_eq(WW1MovementRules.FALL_DAMAGE_MAX, 60.0)
	assert_eq(WW1MovementRules.FALL_DAMAGE_MIN_HEALTH, 1.0)
	assert_eq(float(WW1MovementRules.fall_damage(0.0)), 0.0)
	assert_eq(float(WW1MovementRules.fall_damage(1.8)), 0.0)
	assert_in_delta(float(WW1MovementRules.fall_damage(2.4)), 8.4, 1e-5)
	assert_in_delta(float(WW1MovementRules.fall_damage(2.9)), 15.4, 1e-5)
	assert_eq(float(WW1MovementRules.fall_damage(8.0)), 60.0)
	assert_true((WW1MovementRules.fall_damage(8.0) as float) > (WW1MovementRules.fall_damage(2.4) as float))
	var bad: Variant = WW1MovementRules.fall_damage(-0.1)
	assert_true(bad is Dictionary and (bad as Dictionary).has("error"))
	var bad_type: Variant = WW1MovementRules.fall_damage("1.0")
	assert_true(bad_type is Dictionary and (bad_type as Dictionary).has("error"))


func test_sector_hold_and_assault_zone_radii() -> void:
	var sector: Dictionary = _json(SECTOR_PATH)
	var expected := {
		"front_line": 7.0, "rear_staging": 5.0, "support_trench": 6.0,
		"front_bay_1": 12.0, "front_bay_2": 12.0, "front_traverse": 10.0,
		"front_dugout_position": 8.0, "front_strongpoint": 15.0, "listening_post": 7.0,
	}
	var count: int = 0
	for node_v in (sector.get("trench_nodes", []) as Array):
		var node: Dictionary = node_v as Dictionary
		var role: String = str(node.get("role", ""))
		if expected.has(role):
			assert_in_delta(float(node["radius_m"]), float(expected[role]), 1e-6)
			assert_true(float(node["radius_m"]) <= 20.0)
			count += 1
	assert_eq(count, 18)
	var standards: Dictionary = _json(STANDARDS_PATH)
	var zones: Dictionary = standards["mission_zones"] as Dictionary
	var hold: Dictionary = zones["defense_hold_radius_m"] as Dictionary
	assert_eq(float(hold["front_bay_1"]), 12.0)
	assert_eq(float(hold["front_bay_2"]), 12.0)
	assert_eq(float(hold["front_traverse"]), 10.0)
	assert_eq(float(hold["front_strongpoint"]), 15.0)
	assert_eq(float(zones["zone_grace_m"]), 0.8)
	assert_eq(float(zones["enemy_breach_seconds"]), 3.0)


func test_movement_standards_and_ambient_contract() -> void:
	var standards: Dictionary = _json(STANDARDS_PATH)
	var move: Dictionary = standards["movement"] as Dictionary
	assert_eq(float(move["capsule_radius_m"]), 0.3)
	assert_eq(float(move["capsule_diameter_m"]), 0.6)
	assert_true(bool(move["upper_level_walkable"]))
	assert_true(bool(move["step_off_ledges_allowed"]))
	assert_eq(float(move["fall_safe_height_m"]), 1.8)
	assert_eq(float(move["fall_damage_per_m"]), 14.0)
	assert_eq(float(move["fall_damage_max"]), 60.0)
	assert_eq(float(move["fall_damage_min_health"]), 1.0)
	assert_eq(str(move["crouch_mode"]), "hold")
	var ambient: Dictionary = standards["ambient_battle"] as Dictionary
	assert_true(bool(ambient["enabled"]))
	assert_eq(int(ambient["friendly_actors"]), 18)
	assert_eq(int(ambient["enemy_actors"]), 13)
	assert_eq(int(ambient["friendly_actors"]) + int(ambient["enemy_actors"]), 31)
	assert_eq(int(ambient["enemy_trench_garrison_actors"]), 8)
	assert_eq(int(ambient["enemy_ridge_outpost_actors"]), 5)
	assert_false(bool(ambient["friendly_ambient_damage_to_player"]))
	assert_true(bool(ambient["enemy_garrison_damage_to_player"]))
	assert_true(bool(ambient["enemy_garrison_killable"]))
	assert_false(bool(ambient["counts_as_mission_enemy"]))
	assert_false(bool(ambient["affects_objectives"]))
	assert_false(bool(ambient["affects_wave_or_probe_counts"]))
	var ambient_src: String = FileAccess.get_file_as_string(AMBIENT_SCRIPT)
	for token in [
		"_actors", "FRIENDLY_ACTORS", "ENEMY_ACTORS", "_actor_fire",
		"_update_distant", "get_state", "artillery.distant.boom",
		"weapon.smle.fire", "weapon.gew98.fire",
		"_pick_ridge_picket_positions", "_update_garrison_threat",
		"apply_garrison_hit", "suppress_near", "resolve_incoming_shot",
	]:
		assert_true(ambient_src.contains(token), "ambient battle source missing %s" % token)
	assert_false(ambient_src.contains("take_damage"), "ambient battle must route damage through the mission boundary, never call take_damage")
	var player_src: String = FileAccess.get_file_as_string(PLAYER_SCRIPT)
	for token in [
		"_slide_on_steep_slope", "_drift_downhill_air", "_apply_fall_impact",
		"fall_peak_y", "capsule_clear_of_rise", "FALL_SAFE_HEIGHT_M",
		"_eye_local_offset", "crouch_held", "_crouch_key_down",
		"_stand_clearance_available",
	]:
		assert_true(player_src.contains(token), "player source missing %s" % token)
	var mission_src: String = FileAccess.get_file_as_string(MISSION_SCRIPT)
	for token in [
		"ambient_battle.gd", "_setup_ambient_battle", "get_ambient_state",
		"MAX_EXPOSED_ADVANCERS", "_terrain_cover_at", "ENEMY_EXPOSED_COVER_MAX",
		"_nearest_covered_point", "ENEMY_EXPOSED_TOP_DAMAGE_MULT",
		"resolve_incoming_shot", "get_combat_target_state", "enemy_awareness_rate",
	]:
		assert_true(mission_src.contains(token), "mission source missing %s" % token)


func test_exposed_target_hit_chance_bonus() -> void:
	var rifle: Dictionary = {
		"ai_role": "infantry", "perception_gain": 1.0, "preferred_range": 20.0,
		"vision_range": 42.0, "damage": 15, "health": 60, "movement_speed": 3.0,
	}
	var hidden: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.2, false)
	var exposed: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.2, true)
	assert_greater(exposed, hidden)
	assert_less_equal(exposed, 0.92)
	var moving_exposed: float = Rules.enemy_hit_chance(rifle, 20.0, false, true, false, 1.2, true)
	var moving_hidden: float = Rules.enemy_hit_chance(rifle, 20.0, false, true, false, 1.2, false)
	assert_greater(moving_exposed, moving_hidden)


func test_enemy_locomotion_smoothing_helpers() -> void:
	# Start -> cruise -> stop profile must never jump velocity by more than the
	# configured rate per frame, must not overshoot, and must decelerate to a
	# clean stop (the smoothing wired into trench_mission.gd enemy advance).
	const ACCEL := 9.0
	const DECEL := 13.0
	const TARGET := 2.4
	var dt: float = 1.0 / 60.0
	var speed: float = 0.0
	var max_step: float = 0.0
	var reached: bool = false
	for i in range(240):
		var next: float = EnemyAIRules.stride_speed_blend(speed, TARGET, dt, ACCEL)
		max_step = maxf(max_step, next - speed)
		assert_less_equal(next, TARGET + 1e-6, "speed must not overshoot stride target")
		speed = next
		if speed >= TARGET - 1e-4:
			reached = true
			break
	assert_true(reached, "enemy should reach full stride speed")
	assert_less_equal(max_step, ACCEL * dt + 1e-6, "per-frame velocity step is rate limited")
	var stopping: float = speed
	for i in range(240):
		var next: float = EnemyAIRules.stride_speed_blend(stopping, 0.0, dt, DECEL)
		assert_less_equal(stopping - next, DECEL * dt + 1e-6, "deceleration is rate limited")
		stopping = next
		if stopping <= 0.0:
			break
	assert_in_delta(stopping, 0.0, 1e-6, "enemy eases cleanly to a stop")
	# Ground settle is rate limited in both directions (no vertical pop).
	assert_in_delta(EnemyAIRules.settle_ground_y(2.0, 0.0, 0.1, 12.0), 0.8, 1e-6)
	assert_in_delta(EnemyAIRules.settle_ground_y(0.0, 2.0, 0.1, 12.0), 1.2, 1e-6)


func test_enemy_smoothing_and_idle_scan_source_contract() -> void:
	var mission_src: String = FileAccess.get_file_as_string(MISSION_SCRIPT)
	for token in [
		"ENEMY_ACCEL_RATE", "ENEMY_DECEL_RATE", "ENEMY_GROUND_SETTLE_MPS",
		"stride_speed_blend", "settle_ground_y", "enemy_lod_for_distance_hysteresis",
		"_tint_template_materials",
	]:
		assert_true(mission_src.contains(token), "trench_mission enemy smoothing missing %s" % token)
	var actor_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_enemy_actor.gd")
	assert_true(actor_src.contains("_scan_offset_deg"), "enemy actor should keep the idle scan state")
	assert_true(actor_src.contains("e.y += _scan_offset_deg"), "idle scan should be applied to the held weapon")
	assert_true(actor_src.contains("_update_idle_scan"), "enemy actor should drive idle scan")
	assert_true(actor_src.contains("_visual_rng"), "enemy actor visual kicks should use a seeded per-actor RNG")
	assert_true(actor_src.contains("_muzzle_node"), "enemy actor should resolve the real muzzle socket")
	assert_false(actor_src.contains("_apply_side_tint"), "per-actor material duplication removed (tint baked into templates once)")
	var ambient_src: String = FileAccess.get_file_as_string(AMBIENT_SCRIPT)
	for token in [
		"AMBIENT_OVERLAY_MAX_ACTORS", "AMBIENT_OVERLAY_MAX_M", "overlay_recs",
	]:
		assert_true(ambient_src.contains(token), "ambient_battle missing %s" % token)


func test_enemy_lod_hysteresis_and_visual_seed() -> void:
	# LOD upgrades require clearing the band threshold by a margin; downgrades
	# happen at the hard threshold so actors pacing at 15/35 m don't rebuild.
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(13.0, 1), 0)
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(14.5, 1), 1, "upgrade needs margin below 15 m")
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(15.5, 1), 1)
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(15.5, 0), 1, "downgrade at hard threshold")
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(15.0, 0), 0, "15.0 m is still LOD0")
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(33.0, 2), 1, "upgrade to LOD1 needs margin below 35 m")
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(34.5, 2), 2)
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(35.5, 1), 2, "downgrade to LOD2 at hard threshold")
	assert_eq(Rules.enemy_lod_for_distance_hysteresis(20.0, 2), 1, "plainly inside the band upgrades")


