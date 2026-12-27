extends "res://tests/framework/test_case.gd"

## Deterministic projectile ballistics checks: travel-time hits, swept collision,
## gravity drop, shotgun pellets, cover blocking, moving/dead targets, projectile
## caps/lifetime and host-authoritative fire-request validation.

const MissionScript = preload("res://game/src/ui/mission.gd")


func _info(weapon_id: String) -> Dictionary:
	var service := ContentService.new()
	return service.get_weapon(weapon_id)


func _new_mission(weapon_id: String = "rifle_m24", seed_value: int = 42) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._weapon_id = weapon_id
	mission._weapon_params = {}
	mission._weapon_pose = {"kick": 0.1}
	mission._rng.seed = seed_value
	mission._player_state_by_peer[1] = "alive"
	mission._player_state_by_peer[2] = "alive"
	return mission


func _add_shooter(mission: Variant, peer_id: int = 2, pos: Vector3 = Vector3.ZERO, yaw: float = 0.0) -> Node3D:
	var shooter := Node3D.new()
	shooter.name = "TestShooter_%d" % peer_id
	shooter.position = pos
	shooter.rotation = Vector3(0.0, yaw, 0.0)
	mission.add_child(shooter)
	mission._players_by_peer[peer_id] = shooter
	mission._player_state_by_peer[peer_id] = "alive"
	return shooter


func _add_enemy(mission: Variant, index: int, pos: Vector3, health: int = 500, armor: float = 2.0, alive: bool = true) -> Dictionary:
	var node := Node3D.new()
	node.name = "TestEnemy_%d" % index
	node.position = pos
	mission.add_child(node)
	var enemy := {
		"index": index,
		"id": "german_soldier",
		"name": "German Infantry",
		"health": health,
		"max_health": health,
		"armor": armor,
		"alive": alive,
		"use_models": false,
		"node": node,
		"mesh": null,
		"label": null,
		"hp_bar": null,
		"hit_t": 0.0,
		"flash_parts": [],
	}
	mission._enemies.append(enemy)
	return enemy


func _rolls(count: int, u: float = 0.0, v: float = 0.0) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(Vector2(u, v))
	return out


func _spawn_shot(mission: Variant, weapon_id: String, origin: Vector3, forward: Vector3, spread: float = 0.0, shot_id: int = 1, rolls: Array = []) -> Array:
	var weapon_dict := _info(weapon_id)
	var params := CombatBallistics.weapon_params(weapon_dict)
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	var use_rolls: Array = rolls if not rolls.is_empty() else _rolls(pellet_count)
	return mission._host_spawn_shot(1, weapon_dict, origin, forward, spread, use_rolls, shot_id)


func test_projectile_trajectory_helpers_and_drop_difference() -> void:
	var pistol_drop: Variant = CombatBallistics.projectile_drop_at_distance(100.0, 380.0, 9.81, 0.03)
	var rifle_drop: Variant = CombatBallistics.projectile_drop_at_distance(100.0, 820.0, 9.81, 0.012)
	assert_true(pistol_drop != null and rifle_drop != null)
	assert_greater(float(pistol_drop), float(rifle_drop) * 2.0, "slower pistol should drop much more than rifle")
	assert_greater(float(CombatBallistics.projectile_drop_at_distance(200.0, 380.0, 9.81, 0.03)), float(pistol_drop))
	assert_is_null(CombatBallistics.projectile_drop_at_distance(100.0, 50.0, 9.81, 1.0), "high drag makes distance unreachable")
	assert_is_null(CombatBallistics.projectile_reach_time(100.0, 50.0, 1.0))
	assert_in_delta(float(CombatBallistics.projectile_reach_time(100.0, 500.0, 0.0)), 0.2, 0.0001)
	var dragged: float = float(CombatBallistics.projectile_reach_time(100.0, 500.0, 0.05))
	assert_greater(dragged, 0.2)

	var first := CombatBallistics.advance_projectile(Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -400.0), 0.5, 9.81, 0.0)
	var second := CombatBallistics.advance_projectile(Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -400.0), 0.5, 9.81, 0.0)
	assert_eq(first, second, "advance_projectile must be deterministic")
	var pos: Vector3 = first["position"]
	var vel: Vector3 = first["velocity"]
	assert_in_delta(pos.y, 1.5 - 0.5 * 9.81 * 0.25, 0.0001)
	assert_in_delta(pos.z, -200.0, 0.0001)
	assert_in_delta(vel.y, -9.81 * 0.5, 0.0001)
	var landed := CombatBallistics.simulate_projectile(
		Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), 380.0, 9.81, 0.03, 0.05, 3.0, 500.0, 0.0
	)
	assert_true(bool(landed["hit_ground"]))
	assert_in_delta(float((landed["end_position"] as Vector3).y), 0.0, 0.0002)
	var clipped := CombatBallistics.simulate_projectile(
		Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), 500.0, 9.81, 0.0, 0.05, 1.0, 100.0
	)
	assert_in_delta(float(clipped["distance"]), 100.0, 0.001)
	assert_false(bool(clipped["hit_ground"]))


func test_no_hitscan_damage_applies_after_flight_time() -> void:
	var mission: Variant = _new_mission("rifle_m24", 11)
	_add_shooter(mission, 2)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0)
	var origin := Vector3(0.0, 1.72, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	var result: Dictionary = mission._host_handle_fire_request(
		2, "rifle_m24", origin, forward, 0.0, [Vector2(0.0, 0.0)], 1, 5001
	)
	assert_true(bool(result.get("ok", false)), "valid host fire request should spawn projectiles")
	assert_eq(int(result.get("pellets", 0)), 1)
	assert_false(mission._projectiles.is_empty())
	assert_eq(int(enemy["health"]), 500, "trigger pull must not apply instant hitscan damage")
	assert_eq(str(mission._last_hit_zone), "")
	assert_false(str(mission._hit_feedback).contains("Headshot"))

	mission._update_projectiles(0.01)
	assert_eq(int(enemy["health"]), 500, "projectile still in flight at 8.2 m of 9.84 m")
	assert_eq(int(mission._projectiles.size()), 1)
	mission._update_projectiles(0.01)
	assert_less(int(enemy["health"]), 500, "swept projectile should hit head zone at ~9.84 m")
	assert_eq(str(mission._last_hit_zone), "head")
	assert_true(str(mission._hit_feedback).contains("Headshot"), "hit feedback arrives at impact time")
	assert_true(mission._projectiles.is_empty(), "projectile despawns on impact")
	mission.free()


func test_dispatch_local_shot_spawns_projectile_without_instant_damage() -> void:
	var mission: Variant = _new_mission("rifle_m24", 13)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0)
	var origin := Vector3(0.0, 1.72, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	mission._dispatch_local_shot("rifle_m24", origin, forward, 0.0, [Vector2(0.0, 0.0)])
	assert_eq(mission._projectiles.size(), 1)
	var proj: Dictionary = mission._projectiles[0]
	assert_true(bool(proj.get("authoritative", false)), "solo/host local shots are authoritative")
	assert_eq(int(mission._next_shot_sequence), 1)
	assert_true(int(proj.get("shot_id", 0)) >= 100000)
	assert_eq(int(enemy["health"]), 500, "dispatch must not apply instant damage")
	mission._update_projectiles(0.02)
	assert_less(int(enemy["health"]), 500)
	mission.free()


func test_fast_projectile_swept_step_does_not_tunnel() -> void:
	var mission: Variant = _new_mission("rifle_m24", 12)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -20.0), 500, 2.0)
	_spawn_shot(mission, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 6001)
	assert_eq(int(enemy["health"]), 500)
	# 820 m/s * 0.05 s = 41 m in one tick; swept segment must still catch the target.
	mission._update_projectiles(0.05)
	assert_less(int(enemy["health"]), 500, "fast projectile must not tunnel through target")
	assert_eq(str(mission._last_hit_zone), "head")
	assert_true(mission._projectiles.is_empty())
	mission.free()


func test_runtime_drop_slower_pistol_drops_more_than_rifle() -> void:
	var drops: Dictionary = {}
	for weapon_id in ["pistol_1911", "rifle_m24"]:
		var mission: Variant = _new_mission(weapon_id, 21)
		_spawn_shot(mission, weapon_id, Vector3(0.0, 3.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 7001)
		var steps := 0
		while not mission._projectiles.is_empty() and float(mission._projectiles[0].get("travelled", 0.0)) < 100.0 and steps < 200:
			mission._update_projectiles(0.01)
			steps += 1
		assert_false(mission._projectiles.is_empty(), "projectile should still be active near 100 m")
		var proj: Dictionary = mission._projectiles[0]
		assert_greater_equal(float(proj.get("travelled", 0.0)), 100.0)
		var pos: Vector3 = proj.get("pos", Vector3.ZERO)
		drops[weapon_id] = 3.0 - pos.y
		mission.free()
	var pistol_drop := float(drops.get("pistol_1911", 0.0))
	var rifle_drop := float(drops.get("rifle_m24", 0.0))
	assert_greater(pistol_drop, 0.2, "pistol drop at ~100 m should be clearly observable")
	assert_greater(pistol_drop, rifle_drop * 2.5, "pistol should drop much more than rifle at same distance")


func test_shotgun_pellets_spread_and_split_damage() -> void:
	var mission: Variant = _new_mission("shotgun_12ga", 31)
	var weapon_dict := _info("shotgun_12ga")
	var rolls: Array = []
	for i in range(8):
		rolls.append(Vector2((float(i) + 0.5) / 8.0, float(i % 4) / 4.0))
	var spawned: Array = mission._host_spawn_shot(
		1, weapon_dict, Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), 2.0, rolls, 8001
	)
	assert_eq(spawned.size(), 8)
	assert_eq(mission._projectiles.size(), 8)
	var pellet_indices: Dictionary = {}
	var directions: Dictionary = {}
	for proj in mission._projectiles:
		assert_eq(int(proj.get("shot_id", 0)), 8001)
		assert_true(bool(proj.get("authoritative", false)))
		pellet_indices[int(proj.get("pellet_index", -1))] = true
		var vel: Vector3 = proj.get("velocity", Vector3.ZERO)
		assert_in_delta(vel.length(), 400.0, 0.001)
		directions[vel.snapped(Vector3(0.001, 0.001, 0.001))] = true
		assert_true(int(proj.get("base_damage", 0)) >= 1 and int(proj.get("base_damage", 0)) <= 8)
	assert_eq(pellet_indices.size(), 8)
	assert_greater(directions.size(), 1, "pellet spread should create distinct trajectories")
	mission.free()


func test_world_cover_blocks_projectile_and_ground_collision() -> void:
	var mission: Variant = _new_mission("rifle_m24", 41)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0)
	_spawn_shot(mission, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9001)
	var proj: Dictionary = mission._projectiles[0]
	var wall_hit := {
		"hit": true,
		"position": Vector3(0.0, 1.72, -3.0),
		"normal": Vector3(0.0, 0.0, 1.0),
		"distance": 3.0,
	}
	var blocked: Dictionary = mission._advance_authoritative_projectile(proj, 0.01, wall_hit)
	assert_true(bool(blocked.get("ended", false)))
	assert_eq(str(blocked.get("kind", "")), "world")
	assert_in_delta((blocked.get("point", Vector3.ZERO) as Vector3).z, -3.0, 0.0001)
	assert_eq(int(mission._projectiles[0].get("travelled", 0.0)), 3)
	mission._remove_projectile_at(0)
	mission._finish_projectile(proj, blocked)
	assert_eq(int(enemy["health"]), 500, "closer wall must block enemy hit")
	assert_greater(mission._transient_fx.size(), 0)

	_spawn_shot(mission, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9002)
	var proj2: Dictionary = mission._projectiles[0]
	var far_wall := {
		"hit": true,
		"position": Vector3(0.0, 1.72, -15.0),
		"normal": Vector3(0.0, 0.0, 1.0),
		"distance": 15.0,
	}
	var enemy_wins: Dictionary = mission._advance_authoritative_projectile(proj2, 0.02, far_wall)
	assert_eq(str(enemy_wins.get("kind", "")), "enemy", "nearer enemy hit should win over wall behind")
	mission.free()

	var ground_mission: Variant = _new_mission("pistol_1911", 42)
	_spawn_shot(ground_mission, "pistol_1911", Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9101)
	for _i in range(80):
		if ground_mission._projectiles.is_empty():
			break
		ground_mission._update_projectiles(0.02)
	assert_true(ground_mission._projectiles.is_empty(), "dropped pistol round should fall to ground and despawn")
	assert_greater(ground_mission._impact_decals.size(), 0, "ground/world impact should spawn an impact decal")
	ground_mission.free()


func test_moving_enemy_uses_current_pose_and_dead_enemies_ignored() -> void:
	var mission: Variant = _new_mission("rifle_m24", 51)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0)
	var enemy_node := enemy["node"] as Node3D
	_spawn_shot(mission, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9201)
	mission._update_projectiles(0.008)
	enemy_node.position.x = 5.0
	for _i in range(40):
		if mission._projectiles.is_empty():
			break
		mission._update_projectiles(0.01)
	assert_eq(int(enemy["health"]), 500, "enemy that moved out of the projectile path should not be hit")
	mission.free()

	var mover: Variant = _new_mission("rifle_m24", 52)
	var mover_enemy := _add_enemy(mover, 0, Vector3(5.0, 1.0, -10.0), 500, 2.0)
	var mover_node := mover_enemy["node"] as Node3D
	_spawn_shot(mover, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9202)
	mover._update_projectiles(0.004)
	mover_node.position.x = 0.0
	mover._update_projectiles(0.02)
	assert_less(int(mover_enemy["health"]), 500, "enemy moving into the path should be hit at current tick pose")
	mover.free()

	var dead_mission: Variant = _new_mission("rifle_m24", 53)
	var dead_enemy := _add_enemy(dead_mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0, false)
	_spawn_shot(dead_mission, "rifle_m24", Vector3(0.0, 1.72, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, 9203)
	dead_mission._update_projectiles(0.02)
	assert_eq(int(dead_enemy["health"]), 500, "dead enemies must be ignored")
	assert_eq(int(dead_mission._projectiles.size()), 1, "projectile should pass through dead enemy")
	dead_mission.free()


func test_projectile_cap_lifetime_max_range_and_visual_pool() -> void:
	var mission: Variant = _new_mission("pistol_1911", 61)
	var start_shots := int(mission.MAX_ACTIVE_PROJECTILES) + 12
	for i in range(start_shots):
		_spawn_shot(mission, "pistol_1911", Vector3(0.0, 5.0, 0.0), Vector3(0.0, 1.0, 0.0), 0.0, 10000 + i)
	assert_eq(mission._projectiles.size(), int(mission.MAX_ACTIVE_PROJECTILES), "active projectiles must be capped")
	assert_eq(int(mission._projectiles[0].get("shot_id", 0)), 10000 + (start_shots - int(mission.MAX_ACTIVE_PROJECTILES)))
	for _i in range(120):
		if mission._projectiles.is_empty():
			break
		mission._update_projectiles(0.02)
	assert_true(mission._projectiles.is_empty(), "projectiles must expire by lifetime or range")
	assert_greater_equal(mission._projectile_visual_pool.size(), 1, "ended projectiles should return visuals to the pool")
	_spawn_shot(mission, "pistol_1911", Vector3(0.0, 5.0, 0.0), Vector3(0.0, 1.0, 0.0), 0.0, 20001)
	assert_eq(mission._projectiles.size(), 1)
	assert_greater_equal(mission._projectile_visual_pool.size(), 0)
	mission.free()

	var custom_weapon := {
		"id": "test_short",
		"name": "Short Test Gun",
		"damage_min": 10,
		"damage_max": 10,
		"range": 10,
		"bullet_speed": 100,
		"bullet_gravity": 0,
		"bullet_drag": 0,
		"projectile_lifetime": 5.0,
		"projectile_range": 5,
		"fire_rate": 0.1,
		"magazine_size": 5,
	}
	var short_mission: Variant = _new_mission("test_short", 62)
	short_mission._host_spawn_shot(1, custom_weapon, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, _rolls(1), 1)
	short_mission._update_projectiles(0.1)
	assert_true(short_mission._projectiles.is_empty(), "projectile_range should end flight")
	short_mission.free()

	var life_weapon := custom_weapon.duplicate(true)
	life_weapon["id"] = "test_life"
	life_weapon["projectile_lifetime"] = 0.05
	life_weapon["projectile_range"] = 1000
	var life_mission: Variant = _new_mission("test_life", 63)
	life_mission._host_spawn_shot(1, life_weapon, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.0, _rolls(1), 1)
	life_mission._update_projectiles(0.06)
	assert_true(life_mission._projectiles.is_empty(), "projectile_lifetime should end flight")
	life_mission.free()


func test_host_fire_request_validation_rejects_spoofed_payloads() -> void:
	var mission: Variant = _new_mission("rifle_m24", 71)
	_add_shooter(mission, 2)
	var origin := Vector3(0.0, 1.0, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	var rolls: Array = [Vector2(0.25, 0.5)]

	assert_eq(str(mission._host_validate_fire_request(0, "rifle_m24", origin, forward, 0.0, rolls, 1, 100).get("error", "")), "invalid_sender")
	mission._player_state_by_peer[2] = "dead"
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100).get("error", "")), "shooter_dead")
	mission._player_state_by_peer[2] = "downed"
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100).get("error", "")), "shooter_dead")
	mission._player_state_by_peer[2] = "alive"
	assert_eq(str(mission._host_validate_fire_request(2, "pistol_1911", origin, forward, 0.0, rolls, 1, 100).get("error", "")), "weapon_mismatch")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", Vector3(INF, 0.0, 0.0), forward, 0.0, rolls, 1, 100).get("error", "")), "non_finite")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, Vector3(0.0, 0.0, -5.0), 0.0, rolls, 1, 100).get("error", "")), "bad_direction")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, Vector3.ZERO, 0.0, rolls, 1, 100).get("error", "")), "bad_direction")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, -1.0, rolls, 1, 100).get("error", "")), "bad_spread")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 21.0, rolls, 1, 100).get("error", "")), "bad_spread")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, NAN, rolls, 1, 100).get("error", "")), "bad_spread")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, [], 1, 100).get("error", "")), "bad_rolls")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, [Vector2.ZERO, Vector2.ZERO], 1, 100).get("error", "")), "bad_rolls")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, ["bad"], 1, 100).get("error", "")), "bad_rolls")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, [Vector2(-0.2, 0.5)], 1, 100).get("error", "")), "bad_rolls")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, [Vector2(1.2, 0.5)], 1, 100).get("error", "")), "bad_rolls")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 0, 100).get("error", "")), "bad_shot_id")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 0).get("error", "")), "bad_shot_id")
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", Vector3(0.0, 1.0, 20.0), forward, 0.0, rolls, 1, 100).get("error", "")), "origin_too_far")
	mission._players_by_peer[2].rotation.y = PI
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100).get("error", "")), "facing_away")
	mission._players_by_peer[2].rotation.y = 0.0

	# Valid request consumes host-authoritative ammo, cooldown and shot id.
	var accepted: Dictionary = mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100)
	assert_true(bool(accepted.get("ok", false)), "valid request accepted: %s" % str(accepted))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 7)
	assert_eq(int(mission._projectiles.size()), 1)
	var proj: Dictionary = mission._projectiles[0]
	assert_true(int(proj.get("base_damage", 0)) >= 35 and int(proj.get("base_damage", 0)) <= 45, "host rolls damage, not client")
	assert_false(proj.has("zone"), "client cannot supply zone")
	assert_eq(str(mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 2, 101).get("error", "")), "rate_limited")
	assert_eq(str(mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 102).get("error", "")), "stale_shot")
	mission._host_clock += 1.0
	assert_eq(str(mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 2, 100).get("error", "")), "duplicate_shot")

	# Reload flow refills host-tracked ammo after reload lockout.
	mission._peer_ammo_in_mag[2] = 0
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 3, 103).get("error", "")), "reloading" if mission._host_clock < float(mission._peer_reload_until.get(2, -1.0)) else "empty_magazine")
	var future: float = float(mission._host_clock) + 20.0
	mission._host_clock = future
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 3, 103).get("error", "")), "empty_magazine")
	assert_true(mission._host_apply_reload_request(2))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 8)
	assert_eq(str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 3, 103).get("error", "")), "reloading")
	mission._host_clock = float(mission._peer_reload_until.get(2, 0.0)) + 0.01
	var after_reload: Dictionary = mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 3, 103)
	assert_true(bool(after_reload.get("ok", false)), "fire accepted after reload finishes: %s" % str(after_reload))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 7)
	mission._player_state_by_peer[2] = "dead"
	assert_false(mission._host_apply_reload_request(2))
	assert_false(mission._host_apply_reload_request(0))
	assert_false(mission.has_method("_request_shot_hits_rpc"), "direct client hitscan RPC must be removed")
	assert_false(mission.has_method("_request_damage_enemy_rpc"), "direct client damage RPC must be removed")
	mission.free()


func test_client_visual_and_net_projectile_events() -> void:
	var mission: Variant = _new_mission("rifle_m24", 81)
	var enemy := _add_enemy(mission, 0, Vector3(0.0, 1.0, -10.0), 500, 2.0)
	mission._spawn_visual_shot(77, 2, "rifle_m24", Vector3(0.0, 1.72, 0.0), [Vector3(0.0, 0.0, -1.0)])
	assert_eq(mission._projectiles.size(), 1)
	var proj: Dictionary = mission._projectiles[0]
	assert_false(bool(proj.get("authoritative", true)))
	mission._spawn_visual_shot(77, 2, "rifle_m24", Vector3(0.0, 1.72, 0.0), [Vector3(0.0, 0.0, -1.0)])
	assert_eq(mission._projectiles.size(), 1, "duplicate client visual spawn should be ignored")
	for _i in range(200):
		if mission._projectiles.is_empty():
			break
		mission._update_projectiles(0.01)
	assert_eq(int(enemy["health"]), 500, "client visual projectiles never apply damage")
	assert_true(mission._projectiles.is_empty())
	mission.free()

	var net_mission: Variant = _new_mission("shotgun_12ga", 82)
	var dirs: Array = []
	for i in range(8):
		dirs.append(CombatBallistics.apply_spread_direction(Vector3(0.0, 0.0, -1.0), 2.0, float(i) / 8.0, 0.3))
	net_mission._net_projectile_spawn(8002, 2, "shotgun_12ga", Vector3(0.0, 1.5, 0.0), dirs)
	assert_eq(net_mission._projectiles.size(), 8)
	net_mission._net_projectile_spawn(8002, 2, "shotgun_12ga", Vector3(0.0, 1.5, 0.0), dirs)
	assert_eq(net_mission._projectiles.size(), 8, "duplicate spawn broadcast ignored")
	net_mission._net_projectile_spawn(8003, 2, "shotgun_12ga", Vector3(0.0, 1.5, 0.0), dirs.slice(0, 1))
	net_mission._net_projectile_end(8002, 3, Vector3(0.0, 1.5, -4.0), Vector3(0.0, 0.0, 1.0), true, "torso", false)
	assert_eq(net_mission._projectiles.size(), 8, "one pellet visual removed and one single-pellet visual added")
	assert_greater(net_mission._transient_fx.size(), 0)
	var found_pellet_3 := false
	for remaining in net_mission._projectiles:
		if int(remaining.get("shot_id", 0)) == 8002 and int(remaining.get("pellet_index", -1)) == 3:
			found_pellet_3 = true
	assert_false(found_pellet_3, "impact removes the matching pellet visual")
	net_mission._net_projectile_end(9999, 0, Vector3.ZERO, Vector3.UP, false, "", false)
	assert_eq(net_mission._projectiles.size(), 8, "unknown end event is ignored")
	net_mission.free()
