extends "res://tests/framework/test_case.gd"

## Combat overhaul checks: per-weapon recoil/spread, body-zone hitboxes,
## location damage, host damage pipeline, shared parity fixture and reticle feedback.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")
const FIXTURE_PATH := "res://game/tests/parity/combat_ballistics_cases.json"


func _load_fixture() -> Dictionary:
	var file := FileAccess.open(FIXTURE_PATH, FileAccess.READ)
	assert_is_not_null(file)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(typeof(parsed) == TYPE_DICTIONARY)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func _vec3(raw: Variant) -> Vector3:
	var arr: Array = raw
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


func _make_enemy(index: int, health: int = 60, armor: float = 2.0, alive: bool = true, enemy_id: String = "german_soldier", enemy_name: String = "German Infantry") -> Dictionary:
	return {
		"index": index,
		"id": enemy_id,
		"name": enemy_name,
		"health": health,
		"max_health": health,
		"armor": armor,
		"alive": alive,
		"use_models": false,
		"node": null,
		"mesh": null,
		"label": null,
		"hp_bar": null,
	}


func _new_combat_mission(weapon_id: String, seed_value: int = 42) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._weapon_id = weapon_id
	mission._weapon_params = {}
	mission._weapon_pose = {"kick": 0.1}
	mission._rng.seed = seed_value
	mission._player_state_by_peer[1] = "alive"
	return mission


func test_weapon_data_loads_recoil_spread_params() -> void:
	var service := ContentService.new()
	var weapons := service.load_legacy_weapons()
	assert_true(weapons.size() >= 5)
	for weapon_id in ["rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal"]:
		assert_true(weapons.has(weapon_id), "weapon missing: %s" % weapon_id)
		var params := CombatBallistics.weapon_params(weapons[weapon_id])
		assert_greater(float(params["recoil_vertical"]), 0.0)
		assert_greater_equal(float(params["recoil_horizontal"]), 0.0)
		assert_greater(float(params["recoil_recovery"]), 0.0)
		assert_greater_equal(float(params["spread_hip"]), float(params["spread_ads"]))
		assert_greater(float(params["spread_ads"]), 0.0)
		assert_greater_equal(float(params["spread_max"]), float(params["spread_bloom"]))
		assert_true(float(params["falloff_min"]) >= 0.0 and float(params["falloff_min"]) <= 1.0)
		assert_less_equal(float(params["falloff_start"]), float(params["range"]))
		assert_greater(float(params["bullet_speed"]), 0.0)
		assert_greater(float(params["bullet_gravity"]), 0.0)
		assert_greater_equal(float(params["bullet_drag"]), 0.0)
		assert_greater(float(params["projectile_lifetime"]), 0.0)
		assert_greater(float(params["projectile_range"]), 0.0)
		assert_true(float(params["recoil_horizontal_bias"]) >= -1.0 and float(params["recoil_horizontal_bias"]) <= 1.0)
		var data := WeaponData.from_config(weapons[weapon_id])
		assert_eq(data.id, weapon_id)
		assert_in_delta(data.recoil_vertical, float(params["recoil_vertical"]), 0.0001)
		assert_in_delta(data.spread_hip, float(params["spread_hip"]), 0.0001)
		assert_in_delta(data.bullet_speed, float(params["bullet_speed"]), 0.0001)
		assert_in_delta(data.bullet_gravity, float(params["bullet_gravity"]), 0.0001)
		assert_in_delta(data.projectile_range, float(params["projectile_range"]), 0.0001)
	assert_eq(int(CombatBallistics.weapon_params(weapons["shotgun_12ga"])["pellet_count"]), 8)
	assert_true(bool(CombatBallistics.weapon_params(weapons["mg_browning"])["automatic"]))
	assert_false(bool(CombatBallistics.weapon_params(weapons["rifle_m24"])["automatic"]))
	var pistol := CombatBallistics.weapon_params(weapons["pistol_1911"])
	var garand := CombatBallistics.weapon_params(weapons["rifle_m24"])
	var mg := CombatBallistics.weapon_params(weapons["mg_browning"])
	var shotgun := CombatBallistics.weapon_params(weapons["shotgun_12ga"])
	assert_less(float(pistol["recoil_vertical"]), float(garand["recoil_vertical"]))
	assert_less(float(garand["recoil_vertical"]), float(shotgun["recoil_vertical"]))
	assert_greater(float(pistol["recoil_recovery"]), float(garand["recoil_recovery"]))
	assert_greater(float(garand["recoil_recovery"]), float(mg["recoil_recovery"]))
	assert_greater(float(mg["spread_hip"]), float(garand["spread_hip"]))
	assert_less(float(pistol["bullet_speed"]), float(shotgun["bullet_speed"]))
	assert_less(float(shotgun["bullet_speed"]), float(garand["bullet_speed"]))
	assert_greater_equal(float(mg["bullet_speed"]), 760.0)
	assert_in_delta(float(garand["bullet_gravity"]), 9.81, 0.0001)
	assert_in_delta(float(pistol["bullet_gravity"]), 9.81, 0.0001)
	assert_ne(float(pistol["recoil_horizontal_bias"]), float(garand["recoil_horizontal_bias"]))


func test_recoil_growth_ads_recovery_and_spread_bloom() -> void:
	var hip_a := CombatBallistics.recoil_impulse(2.3, 0.65, 0.1, 0, 0.0, 0.2)
	var hip_b := CombatBallistics.recoil_impulse(2.3, 0.65, 0.1, 0, 0.0, 0.2)
	assert_eq(hip_a, hip_b)
	var later := CombatBallistics.recoil_impulse(2.3, 0.65, 0.1, 4, 0.0, 0.2)
	assert_greater(float(later["vertical"]), float(hip_a["vertical"]))
	var capped := CombatBallistics.recoil_impulse(1.0, 0.4, 0.1, 200, 0.0, 0.0)
	assert_in_delta(float(capped["vertical"]), CombatBallistics.RECOIL_GROWTH_CAP, 0.0001)
	var ads := CombatBallistics.recoil_impulse(2.3, 0.65, 0.1, 4, 1.0, 0.2)
	assert_in_delta(float(ads["vertical"]), float(later["vertical"]) * CombatBallistics.ADS_RECOIL_VERTICAL_SCALE, 0.0001)
	assert_less(absf(float(ads["horizontal"])), absf(float(later["horizontal"])))
	var signs: Array[int] = []
	for i in range(4):
		var value := float(CombatBallistics.recoil_impulse(1.5, 0.5, 0.0, i, 0.0, 0.0)["horizontal"])
		signs.append(1 if value > 0.0 else -1)
	assert_eq(signs, [1, -1, 1, -1])
	var recovered := CombatBallistics.recover_recoil(4.0, -2.0, 8.5, 0.1)
	assert_true(float(recovered["pitch"]) > 0.0 and float(recovered["pitch"]) < 4.0)
	assert_true(float(recovered["yaw"]) < 0.0 and float(recovered["yaw"]) > -2.0)
	var snapped := CombatBallistics.recover_recoil(0.0004, -0.0004, 9.0, 1.0)
	assert_eq(float(snapped["pitch"]), 0.0)
	assert_eq(float(snapped["yaw"]), 0.0)
	assert_eq(CombatBallistics.recover_recoil(1.0, -1.0, 9.0, 0.0), {"pitch": 1.0, "yaw": -1.0})

	var hip_spread := CombatBallistics.spread_degrees(1.0, 0.2, 0.8, 0.0, false, false, 0.0)
	var ads_spread := CombatBallistics.spread_degrees(1.0, 0.2, 0.8, 1.0, false, false, 0.0)
	var moving_spread := CombatBallistics.spread_degrees(1.0, 0.2, 0.8, 0.0, true, false, 0.0)
	var crouch_spread := CombatBallistics.spread_degrees(1.0, 0.2, 0.8, 0.0, true, true, 0.0)
	var bloom_spread := CombatBallistics.spread_degrees(1.0, 0.2, 0.8, 0.0, false, false, 1.5)
	assert_less(ads_spread, hip_spread)
	assert_greater(moving_spread, hip_spread)
	assert_less(crouch_spread, moving_spread)
	assert_in_delta(bloom_spread, hip_spread + 1.5, 0.0001)

	var mission: Variant = _new_combat_mission("rifle_m24", 42)
	mission._register_recoil_shot(0.0, false, false, 0.1)
	var first_pitch := float(mission._recoil_pitch)
	assert_greater(first_pitch, 0.0)
	assert_greater(float(mission._spread_bloom), 0.0)
	mission._register_recoil_shot(0.0, false, false, 0.1)
	assert_greater(float(mission._recoil_pitch), first_pitch)
	assert_eq(int(mission._recoil_shot_index), 2)
	var before_recover := float(mission._recoil_pitch)
	for i in range(6):
		mission._update_feedback_fx(0.05)
	assert_less(absf(float(mission._recoil_pitch)), absf(before_recover))
	assert_less(float(mission._spread_bloom), 2.6)
	for i in range(80):
		mission._update_feedback_fx(0.1)
	assert_in_delta(float(mission._recoil_pitch), 0.0, 0.001)
	assert_in_delta(float(mission._spread_bloom), 0.0, 0.01)
	mission.free()

	var ads_mission: Variant = _new_combat_mission("rifle_m24", 42)
	ads_mission._aim_blend = 1.0
	ads_mission._register_recoil_shot(1.0, false, false, 0.1)
	var hip_mission: Variant = _new_combat_mission("rifle_m24", 42)
	hip_mission._register_recoil_shot(0.0, false, false, 0.1)
	assert_less(float(ads_mission._recoil_pitch), float(hip_mission._recoil_pitch), "ADS should reduce camera climb")
	ads_mission.free()
	hip_mission.free()

	var mg_mission: Variant = _new_combat_mission("mg_browning", 7)
	for i in range(20):
		mg_mission._register_recoil_shot(0.0, false, false, 0.05)
	assert_in_delta(float(mg_mission._spread_bloom), 4.2, 0.001, "MG bloom should cap at spread_max")
	assert_greater(int(mg_mission._recoil_shot_index), 5)
	mg_mission.free()


func test_cone_spread_is_deterministic_with_seed() -> void:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 99
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 99
	var forward := Vector3(0.0, 0.0, -1.0)
	var first: Array[Vector3] = []
	var second: Array[Vector3] = []
	for i in range(6):
		first.append(CombatBallistics.apply_spread(forward, 3.0, rng_a))
		second.append(CombatBallistics.apply_spread(forward, 3.0, rng_b))
	for i in range(first.size()):
		assert_in_delta(first[i].x, second[i].x, 0.00001)
		assert_in_delta(first[i].y, second[i].y, 0.00001)
		assert_in_delta(first[i].z, second[i].z, 0.00001)
		var angle := rad_to_deg(acos(clampf(first[i].dot(forward), -1.0, 1.0)))
		assert_true(angle >= 0.0 and angle <= 3.0001)
	assert_eq(CombatBallistics.apply_spread(forward, 0.0, rng_a), forward)


func test_hitbox_zone_geometry_and_obstruction() -> void:
	var cases := [
		[Vector3(0.0, 0.72, 5.0), Vector3(0.0, 0.0, -1.0), "head", "head", 4.84],
		[Vector3(0.0, 0.25, 5.0), Vector3(0.0, 0.0, -1.0), "torso", "torso", 4.85],
		[Vector3(-0.33, 0.23, 5.0), Vector3(0.0, 0.0, -1.0), "arm", "arm_l", 4.90],
		[Vector3(0.33, 0.23, 5.0), Vector3(0.0, 0.0, -1.0), "arm", "arm_r", 4.90],
		[Vector3(-0.13, -0.42, 5.0), Vector3(0.0, 0.0, -1.0), "leg", "leg_l", 4.88],
		[Vector3(0.13, -0.42, 5.0), Vector3(0.0, 0.0, -1.0), "leg", "leg_r", 4.88],
	]
	for item in cases:
		var hit := CombatBallistics.locate_hit(item[0], item[1], Vector3.ZERO, 0.0)
		assert_false(hit.is_empty(), "expected zone hit")
		assert_eq(str(hit.get("zone", "")), str(item[2]))
		assert_eq(str(hit.get("part", "")), str(item[3]))
		assert_in_delta(float(hit.get("distance", 0.0)), float(item[4]), 0.0001)
	assert_true(CombatBallistics.locate_hit(Vector3(0.0, 1.3, 5.0), Vector3(0.0, 0.0, -1.0), Vector3.ZERO, 0.0).is_empty())
	assert_true(CombatBallistics.locate_hit(Vector3(0.0, -0.42, 5.0), Vector3(0.0, 0.0, -1.0), Vector3.ZERO, 0.0).is_empty())
	assert_true(CombatBallistics.locate_hit(Vector3(0.0, 0.72, 5.0), Vector3(0.0, 0.0, 1.0), Vector3.ZERO, 0.0).is_empty())
	assert_true(CombatBallistics.locate_hit(Vector3(0.0, 0.72, 5.0), Vector3(0.0, 0.0, -1.0), Vector3.ZERO, 0.0, 1.0e9, false).is_empty(), "dead enemies must be ignored")
	assert_true(CombatBallistics.locate_hit(Vector3(0.0, 0.72, 5.0), Vector3(0.0, 0.0, -1.0), Vector3.ZERO, 0.0, 3.0).is_empty(), "wall closer than target blocks hit")
	assert_true(CombatBallistics.is_hit_blocked(4.84, 3.0))
	assert_false(CombatBallistics.is_hit_blocked(2.0, 3.0))
	var rotated := CombatBallistics.locate_hit(Vector3(10.0, 0.25, 0.33), Vector3(0.0, 0.0, -1.0), Vector3(10.0, 0.0, 0.0), 90.0)
	assert_false(rotated.is_empty())
	assert_eq(str(rotated.get("zone", "")), "arm")
	var angled_x := sqrt(0.5) * 5.0
	var angled := CombatBallistics.locate_hit(
		Vector3(10.0 + angled_x, 0.72, 5.0 + angled_x),
		Vector3(-sqrt(0.5), 0.0, -sqrt(0.5)),
		Vector3(10.0, 0.0, 5.0),
		45.0
	)
	assert_false(angled.is_empty())
	assert_eq(str(angled.get("zone", "")), "head")
	assert_in_delta(float(angled.get("distance", 0.0)), 4.84, 0.0002)


func test_location_damage_multipliers_falloff_armor_and_kill_thresholds() -> void:
	assert_in_delta(CombatBallistics.zone_multiplier("head"), 2.75, 0.0001)
	assert_in_delta(CombatBallistics.zone_multiplier("torso"), 1.0, 0.0001)
	assert_in_delta(CombatBallistics.zone_multiplier("arm"), 0.70, 0.0001)
	assert_in_delta(CombatBallistics.zone_multiplier("leg"), 0.65, 0.0001)
	assert_true(CombatBallistics.is_valid_zone("head"))
	assert_false(CombatBallistics.is_valid_zone("tail"))
	assert_eq(CombatBallistics.calculate_hit_damage(40, "torso", 5.0, 80.0, 50.0, 0.62, 2.0), 20)
	assert_in_delta(CombatBallistics.distance_falloff(65.0, 50.0, 80.0, 0.6), 0.8, 0.0001)
	assert_in_delta(CombatBallistics.distance_falloff(80.0, 50.0, 80.0, 0.6), 0.6, 0.0001)
	assert_eq(CombatBallistics.calculate_hit_damage(40, "head", 5.0, 80.0, 50.0, 0.62, 0.0), 110)
	assert_eq(CombatBallistics.calculate_hit_damage(40, "head", 5.0, 80.0, 50.0, 0.62, 2.0), 82)
	assert_eq(CombatBallistics.calculate_hit_damage(1, "leg", 999.0, 10.0, 1.0, 0.01, 4.0), 1)
	assert_eq(CombatBallistics.pellet_damage(60, 8), 7)
	assert_eq(CombatBallistics.pellet_damage(40, 8), 5)
	assert_eq(CombatBallistics.pellet_damage(45, 1), 45)

	var service := ContentService.new()
	var garand_config := service.get_weapon("rifle_m24")
	var params := CombatBallistics.weapon_params(garand_config)
	var soldier := service.get_enemy("german_soldier")
	var sergeant := service.get_enemy("german_sergeant")
	for roll in [35, 40, 45]:
		var dmg := CombatBallistics.calculate_hit_damage(
			int(roll),
			"head",
			5.0,
			float(params["range"]),
			float(params["falloff_start"]),
			float(params["falloff_min"]),
			float(soldier["armor_value"])
		)
		assert_greater_equal(dmg, int(soldier["health"]), "standard infantry should die to rifle headshot")
	var sergeant_low := CombatBallistics.calculate_hit_damage(
		35, "head", 5.0, float(params["range"]), float(params["falloff_start"]), float(params["falloff_min"]), float(sergeant["armor_value"])
	)
	var sergeant_high := CombatBallistics.calculate_hit_damage(
		45, "head", 5.0, float(params["range"]), float(params["falloff_start"]), float(params["falloff_min"]), float(sergeant["armor_value"])
	)
	assert_greater_equal(sergeant_low, int(sergeant["health"]), "sergeant should die to headshot at 35 damage roll")
	assert_greater_equal(sergeant_high, int(sergeant["health"]))
	var torso := CombatBallistics.calculate_hit_damage(40, "torso", 5.0, 80.0, 50.0, 0.62, 2.0)
	var arm := CombatBallistics.calculate_hit_damage(40, "arm", 5.0, 80.0, 50.0, 0.62, 2.0)
	var leg := CombatBallistics.calculate_hit_damage(40, "leg", 5.0, 80.0, 50.0, 0.62, 2.0)
	assert_less(arm, torso)
	assert_less(leg, arm)


func test_parity_fixture_matches_gdscript_ballistics() -> void:
	var fixture := _load_fixture()
	var service := ContentService.new()
	var weapon_cases: Array = fixture.get("weapon_param_cases", [])
	assert_true(weapon_cases.size() >= 5)
	for raw in weapon_cases:
		var case_data: Dictionary = raw
		var config := service.get_weapon(str(case_data.get("id", "")))
		var params := CombatBallistics.weapon_params(config)
		var expected: Dictionary = case_data.get("expected", {})
		for key in expected.keys():
			var exp: Variant = expected[key]
			var actual: Variant = params.get(key)
			if exp is bool:
				assert_eq(bool(actual), bool(exp), "%s:%s" % [str(case_data.get("id", "")), str(key)])
			elif typeof(actual) == TYPE_STRING:
				assert_eq(str(actual), str(exp), "%s:%s" % [str(case_data.get("id", "")), str(key)])
			else:
				assert_in_delta(float(actual), float(exp), 0.0001, "%s:%s" % [str(case_data.get("id", "")), str(key)])

	var recoil_cases: Array = fixture.get("recoil_cases", [])
	assert_true(recoil_cases.size() >= 5)
	for raw in recoil_cases:
		var c: Dictionary = raw
		var result := CombatBallistics.recoil_impulse(
			float(c["vertical"]),
			float(c["horizontal"]),
			float(c["growth"]),
			int(c["shot_index"]),
			float(c["aim_blend"]),
			float(c["horizontal_roll"]),
			float(c.get("horizontal_bias", 0.0))
		)
		var expected: Dictionary = c["expected"]
		assert_in_delta(float(result["vertical"]), float(expected["vertical"]), 0.0001)
		assert_in_delta(float(result["horizontal"]), float(expected["horizontal"]), 0.0001)

	var recovery_cases: Array = fixture.get("recovery_cases", [])
	assert_true(recovery_cases.size() >= 4)
	for raw in recovery_cases:
		var c: Dictionary = raw
		var result := CombatBallistics.recover_recoil(float(c["pitch"]), float(c["yaw"]), float(c["recovery_rate"]), float(c["delta"]))
		var expected: Dictionary = c["expected"]
		assert_in_delta(float(result["pitch"]), float(expected["pitch"]), 0.0001)
		assert_in_delta(float(result["yaw"]), float(expected["yaw"]), 0.0001)

	var spread_cases: Array = fixture.get("spread_cases", [])
	assert_true(spread_cases.size() >= 5)
	for raw in spread_cases:
		var c: Dictionary = raw
		var result := CombatBallistics.spread_degrees(
			float(c["spread_hip"]),
			float(c["spread_ads"]),
			float(c["spread_move"]),
			float(c["aim_blend"]),
			bool(c["moving"]),
			bool(c["crouched"]),
			float(c["bloom"])
		)
		assert_in_delta(result, float(c["expected"]), 0.0001, str(c.get("name", "")))

	var damage_cases: Array = fixture.get("damage_cases", [])
	assert_true(damage_cases.size() >= 10)
	for raw in damage_cases:
		var c: Dictionary = raw
		var result := CombatBallistics.calculate_hit_damage(
			int(c["base_damage"]),
			str(c["zone"]),
			float(c["distance"]),
			float(c["weapon_range"]),
			float(c["falloff_start"]),
			float(c["falloff_min"]),
			float(c["armor_value"])
		)
		assert_eq(result, int(c["expected"]), str(c.get("name", "")))

	for raw in fixture.get("pellet_cases", []):
		var c: Dictionary = raw
		assert_eq(CombatBallistics.pellet_damage(int(c["base_damage"]), int(c["pellet_count"])), int(c["expected"]))

	var hit_cases: Array = fixture.get("hit_cases", [])
	assert_true(hit_cases.size() >= 10)
	for raw in hit_cases:
		var c: Dictionary = raw
		var hit := CombatBallistics.locate_hit(
			_vec3(c["origin"]),
			_vec3(c["direction"]),
			_vec3(c["target_pos"]),
			float(c["target_yaw"]),
			float(c["max_distance"]),
			bool(c["alive"])
		)
		var expected: Dictionary = c["expected"]
		if not bool(expected["hit"]):
			assert_true(hit.is_empty(), str(c.get("name", "")))
			continue
		assert_false(hit.is_empty(), str(c.get("name", "")))
		assert_eq(str(hit.get("zone", "")), str(expected["zone"]), str(c.get("name", "")))
		assert_eq(str(hit.get("part", "")), str(expected["part"]), str(c.get("name", "")))
		assert_in_delta(float(hit.get("distance", 0.0)), float(expected["distance"]), 0.0002, str(c.get("name", "")))
		var exp_point := _vec3(expected["point"])
		var point: Vector3 = hit.get("point", Vector3.ZERO)
		assert_in_delta(point.x, exp_point.x, 0.0002)
		assert_in_delta(point.y, exp_point.y, 0.0002)
		assert_in_delta(point.z, exp_point.z, 0.0002)

	for raw in fixture.get("spread_dir_cases", []):
		var c: Dictionary = raw
		var result := CombatBallistics.apply_spread_direction(
			_vec3(c["forward"]),
			float(c["spread"]),
			float(c["roll_u"]),
			float(c["roll_v"])
		)
		var expected := _vec3(c["expected"])
		assert_in_delta(result.x, expected.x, 0.0002, str(c.get("name", "")))
		assert_in_delta(result.y, expected.y, 0.0002, str(c.get("name", "")))
		assert_in_delta(result.z, expected.z, 0.0002, str(c.get("name", "")))

	var segment_cases: Array = fixture.get("segment_cases", [])
	assert_true(segment_cases.size() >= 4)
	for raw in segment_cases:
		var c: Dictionary = raw
		var hit := CombatBallistics.locate_hit_segment(
			_vec3(c["start"]),
			_vec3(c["end"]),
			_vec3(c["target_pos"]),
			float(c["target_yaw"]),
			bool(c["alive"])
		)
		var expected: Dictionary = c["expected"]
		if not bool(expected["hit"]):
			assert_true(hit.is_empty(), str(c.get("name", "")))
			continue
		assert_false(hit.is_empty(), str(c.get("name", "")))
		assert_eq(str(hit.get("zone", "")), str(expected["zone"]), str(c.get("name", "")))
		assert_eq(str(hit.get("part", "")), str(expected["part"]), str(c.get("name", "")))
		assert_in_delta(float(hit.get("distance", 0.0)), float(expected["distance"]), 0.0002, str(c.get("name", "")))
		var point: Vector3 = hit.get("point", Vector3.ZERO)
		var exp_point := _vec3(expected["point"])
		assert_in_delta(point.x, exp_point.x, 0.0002)
		assert_in_delta(point.y, exp_point.y, 0.0002)
		assert_in_delta(point.z, exp_point.z, 0.0002)

	var step_cases: Array = fixture.get("projectile_step_cases", [])
	assert_true(step_cases.size() >= 4)
	for raw in step_cases:
		var c: Dictionary = raw
		var velocity := CombatBallistics.initial_projectile_velocity(_vec3(c["direction"]), float(c["speed"]))
		var position := _vec3(c["origin"])
		var expected: Dictionary = c["expected"]
		var exp_initial := _vec3(expected["initial_velocity"])
		assert_in_delta(velocity.x, exp_initial.x, 0.0002, str(c.get("name", "")))
		assert_in_delta(velocity.y, exp_initial.y, 0.0002, str(c.get("name", "")))
		assert_in_delta(velocity.z, exp_initial.z, 0.0002, str(c.get("name", "")))
		for _i in range(int(c["steps"])):
			var step := CombatBallistics.advance_projectile(
				position, velocity, float(c["delta"]), float(c["gravity"]), float(c["drag"])
			)
			position = step["position"]
			velocity = step["velocity"]
		var exp_position := _vec3(expected["position"])
		var exp_velocity := _vec3(expected["velocity"])
		assert_in_delta(position.x, exp_position.x, 0.001, str(c.get("name", "")))
		assert_in_delta(position.y, exp_position.y, 0.001, str(c.get("name", "")))
		assert_in_delta(position.z, exp_position.z, 0.001, str(c.get("name", "")))
		assert_in_delta(velocity.x, exp_velocity.x, 0.001, str(c.get("name", "")))
		assert_in_delta(velocity.y, exp_velocity.y, 0.001, str(c.get("name", "")))
		assert_in_delta(velocity.z, exp_velocity.z, 0.001, str(c.get("name", "")))

	for raw in fixture.get("drop_cases", []):
		var c: Dictionary = raw
		var reach: Variant = CombatBallistics.projectile_reach_time(float(c["distance"]), float(c["speed"]), float(c["drag"]))
		var drop: Variant = CombatBallistics.projectile_drop_at_distance(float(c["distance"]), float(c["speed"]), float(c["gravity"]), float(c["drag"]))
		var expected: Dictionary = c["expected"]
		if bool(expected["reach_valid"]):
			assert_true(reach != null, str(c.get("name", "")))
			assert_in_delta(float(reach), float(expected["reach_time"]), 0.0002, str(c.get("name", "")))
		else:
			assert_is_null(reach, str(c.get("name", "")))
		if bool(expected["drop_valid"]):
			assert_true(drop != null, str(c.get("name", "")))
			assert_in_delta(float(drop), float(expected["drop"]), 0.0002, str(c.get("name", "")))
		else:
			assert_is_null(drop, str(c.get("name", "")))

	var trajectory_cases: Array = fixture.get("trajectory_cases", [])
	assert_true(trajectory_cases.size() >= 4)
	for raw in trajectory_cases:
		var c: Dictionary = raw
		var ground_value: Variant = c.get("ground_y", null)
		var result := CombatBallistics.simulate_projectile(
			_vec3(c["origin"]),
			_vec3(c["direction"]),
			float(c["speed"]),
			float(c["gravity"]),
			float(c["drag"]),
			float(c["delta"]),
			float(c["max_time"]),
			float(c["max_range"]),
			ground_value
		)
		var expected: Dictionary = c["expected"]
		var end_pos: Vector3 = result["end_position"]
		var end_vel: Vector3 = result["end_velocity"]
		var exp_pos := _vec3(expected["end_position"])
		var exp_vel := _vec3(expected["end_velocity"])
		assert_in_delta(end_pos.x, exp_pos.x, 0.001, str(c.get("name", "")))
		assert_in_delta(end_pos.y, exp_pos.y, 0.001, str(c.get("name", "")))
		assert_in_delta(end_pos.z, exp_pos.z, 0.001, str(c.get("name", "")))
		assert_in_delta(end_vel.x, exp_vel.x, 0.001, str(c.get("name", "")))
		assert_in_delta(end_vel.y, exp_vel.y, 0.001, str(c.get("name", "")))
		assert_in_delta(end_vel.z, exp_vel.z, 0.001, str(c.get("name", "")))
		assert_in_delta(float(result["flight_time"]), float(expected["flight_time"]), 0.001, str(c.get("name", "")))
		assert_in_delta(float(result["distance"]), float(expected["distance"]), 0.001, str(c.get("name", "")))
		assert_eq(bool(result["hit_ground"]), bool(expected["hit_ground"]), str(c.get("name", "")))
		assert_eq((result["samples"] as Array).size(), int(expected["samples"]), str(c.get("name", "")))
		assert_eq((result["times"] as Array).size(), int(expected["times"]), str(c.get("name", "")))


func test_host_damage_pipeline_headshots_limbs_falloff_pellets_and_validation() -> void:
	var mission: Variant = _new_combat_mission("rifle_m24", 3)
	var enemies: Array[Dictionary] = [_make_enemy(0, 60, 2.0, true), _make_enemy(1, 60, 2.0, true)]
	mission._enemies = enemies
	mission._host_apply_shot_hits(1, [{"enemy_index": 0, "zone": "head", "distance": 5.0}])
	assert_false(bool(mission._enemies[0]["alive"]), "M1 headshot should kill standard infantry")
	assert_eq(int(mission._enemies[0]["health"]), 0)
	assert_eq(str(mission._last_hit_zone), "head")
	assert_true(mission._hit_marker_headshot)
	assert_greater(mission._hit_marker_timer, 0.0)
	assert_true(str(mission._hit_feedback).contains("Headshot"), "headshot kill feedback should be explicit")
	assert_true(bool(mission._enemies[1]["alive"]), "bystander enemy must be untouched")

	var enemies_torso: Array[Dictionary] = [_make_enemy(0, 100, 2.0, true)]
	mission._enemies = enemies_torso
	mission._host_apply_shot_hits(1, [{"enemy_index": 0, "zone": "tail", "distance": 5.0}])
	assert_eq(int(mission._enemies[0]["health"]), 100, "invalid zone must be rejected")
	mission._host_apply_shot_hits(1, ["bad", {}, {"enemy_index": 99, "zone": "torso", "distance": 5.0}])
	assert_eq(int(mission._enemies[0]["health"]), 100)
	mission._host_apply_shot_hits(1, [{"enemy_index": 0, "zone": "torso", "distance": 500.0}])
	assert_eq(int(mission._enemies[0]["health"]), 100, "out-of-range hit must be rejected")
	mission._enemies[0]["alive"] = false
	mission._host_apply_shot_hits(1, [{"enemy_index": 0, "zone": "torso", "distance": 5.0}])
	assert_eq(int(mission._enemies[0]["health"]), 100, "dead enemies must be ignored")
	mission.free()

	var torso_mission: Variant = _new_combat_mission("rifle_m24", 5)
	var torso_enemies: Array[Dictionary] = [_make_enemy(0, 100, 2.0, true), _make_enemy(1, 100, 0.0, true)]
	torso_mission._enemies = torso_enemies
	torso_mission._host_apply_shot_hits(1, [{"enemy_index": 0, "zone": "torso", "distance": 10.0}])
	var torso_damage := 100 - int(torso_mission._enemies[0]["health"])
	assert_true(torso_damage >= 17 and torso_damage <= 22, "armored torso damage out of expected range: %s" % torso_damage)
	assert_false(torso_mission._hit_marker_headshot)
	torso_mission._host_apply_shot_hits(1, [{"enemy_index": 1, "zone": "arm", "distance": 10.0}])
	assert_true(str(torso_mission._hit_feedback).contains("(arm)"), "limb hit feedback should mention zone")
	var arm_damage := 100 - int(torso_mission._enemies[1]["health"])
	assert_true(arm_damage >= 24 and arm_damage <= 32, "unarmored arm damage out of expected range: %s" % arm_damage)
	torso_mission.free()

	var shotgun_mission: Variant = _new_combat_mission("shotgun_12ga", 9)
	var shotgun_enemies: Array[Dictionary] = [_make_enemy(0, 200, 2.0, true), _make_enemy(1, 200, 0.0, true)]
	shotgun_mission._enemies = shotgun_enemies
	var pellets: Array = []
	for i in range(8):
		pellets.append({"enemy_index": 0, "zone": "torso", "distance": 3.0})
	shotgun_mission._host_apply_shot_hits(1, pellets)
	var pellet_total := 200 - int(shotgun_mission._enemies[0]["health"])
	assert_true(pellet_total >= 16 and pellet_total < 80, "pellet damage should be split across 8 pellets: %s" % pellet_total)
	assert_eq(int(shotgun_mission._enemies[1]["health"]), 200)
	shotgun_mission.free()


func test_reticle_headshot_accent_and_spread_feedback() -> void:
	var hip := MissionHudScript.reticle_state(0.0, 0.0, 0.0, false)
	assert_false(bool(hip["visible"]), "hip-fire has no permanent HUD aiming dot")
	assert_eq(str(hip["text"]), "")
	var aimed := MissionHudScript.reticle_state(0.8, 0.0, 0.0, false)
	assert_false(bool(aimed["visible"]), "ADS has no generic HUD dot")
	assert_eq(str(aimed["text"]), "")
	var hit := MissionHudScript.reticle_state(0.0, 0.2, 0.0, false)
	assert_true(bool(hit["visible"]))
	assert_eq(str(hit["text"]), "X")
	assert_eq(hit["color"], MissionHudScript.COLOR_RUST)
	var head := MissionHudScript.reticle_state(0.0, 0.2, 0.0, false, true)
	assert_true(bool(head["visible"]))
	assert_eq(str(head["text"]), "X")
	assert_eq(head["color"], MissionHudScript.COLOR_HEADSHOT)
	assert_true(bool(head["headshot"]))
	var bloomed := MissionHudScript.reticle_state(0.0, 0.0, 0.0, false, false, 0.75)
	assert_false(bool(bloomed["visible"]), "spread bloom must not summon a center reticle")
	assert_eq(str(bloomed["text"]), "")
	assert_in_delta(float(bloomed["spread"]), 0.75, 0.0001)
	var dead := MissionHudScript.reticle_state(0.0, 0.2, 0.0, true, true)
	assert_false(bool(dead["visible"]))

	var mission: Variant = MissionScript.new()
	mission._build_hud()
	mission._hit_marker_timer = 0.2
	mission._hit_marker_headshot = true
	mission._update_feedback_fx(0.01)
	assert_eq(mission._crosshair_label.text, "X")
	assert_true(mission._crosshair_label.visible)
	assert_eq(mission._crosshair_label.get_theme_color("font_color"), MissionHudScript.COLOR_HEADSHOT)
	mission._hit_marker_timer = 0.0
	mission._hit_marker_headshot = false
	mission._spread_bloom = 2.0
	mission._update_feedback_fx(0.0)
	assert_false(mission._crosshair_label.visible)
	assert_eq(mission._crosshair_label.text, "")
	assert_eq(mission._crosshair_label.scale, Vector2.ONE, "bloom must not scale a permanent hip reticle")
	mission._hit_marker_timer = 0.05
	mission._update_feedback_fx(0.06)
	assert_false(mission._crosshair_label.visible, "hit marker should fade once its brief timer expires")
	mission.free()
