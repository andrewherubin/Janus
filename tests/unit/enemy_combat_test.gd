extends "res://tests/framework/test_case.gd"

## Enemy combat fairness, conditional enemy labels, sprint-to-fire weapon
## handling and client bleed-out display tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")


func _save_gamestate() -> Dictionary:
	return {
		"roster": GameState.roster,
		"objectives": GameState.objectives,
		"active_contract": GameState.active_contract,
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"mission_started": GameState.mission_started,
		"last_result": GameState.last_result,
		"last_reward_summary": GameState.last_reward_summary,
		"mission_reward_claimed": GameState.mission_reward_claimed,
		"mission_hp": GameState.mission_hp,
		"mission_max_hp": GameState.mission_max_hp,
		"mission_dead": GameState.mission_dead,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.roster = saved["roster"]
	GameState.objectives = saved["objectives"]
	GameState.active_contract = saved["active_contract"]
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.mission_started = saved["mission_started"]
	GameState.last_result = saved["last_result"]
	GameState.last_reward_summary = saved["last_reward_summary"]
	GameState.mission_reward_claimed = saved["mission_reward_claimed"]
	GameState.mission_hp = int(saved["mission_hp"])
	GameState.mission_max_hp = int(saved["mission_max_hp"])
	GameState.mission_dead = bool(saved["mission_dead"])


func _setup_active_merc(health: int = 100) -> MercenaryData:
	GameState.ensure_starter_roster()
	if GameState.roster.is_empty():
		GameState.new_profile(false)
	var merc := GameState.get_active_merc()
	GameState.mission_hp = health
	GameState.mission_max_hp = 100
	GameState.mission_dead = false
	return merc


func _make_enemy(index: int, enemy_id: String = "german_soldier", attack_range: float = 8.0, damage: int = 10) -> Dictionary:
	return {
		"index": index,
		"id": enemy_id,
		"name": "German Infantry" if enemy_id == "german_soldier" else "German Sergeant",
		"health": 60,
		"max_health": 60,
		"alive": true,
		"attack_range": attack_range,
		"damage": damage,
		"fire_cooldown": 0.0,
		"aiming": false,
		"aim_timer": 0.0,
		"burst_left": 0,
		"aim_glint": null,
		"muzzle": null,
		"gun": null,
		"gun_base": Vector3.ZERO,
		"recoil": 0.0,
		"muzzle_t": 0.0,
	}


func _make_attack_mission(seed_value: int) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._weapon_id = "rifle_m24"
	mission._weapon_params = {}
	mission._weapon_pose = {"kick": 0.1}
	mission._rng.seed = seed_value
	mission._player = CharacterBody3D.new()
	mission._player.position = Vector3.ZERO
	mission.add_child(mission._player)
	mission._player_state_by_peer[1] = "alive"
	return mission


func test_enemy_combat_rules_are_deterministic_and_bounded() -> void:
	assert_in_delta(EnemyCombatRules.aim_delay(0), EnemyCombatRules.AIM_DELAY_BASE, 0.0001)
	assert_greater(EnemyCombatRules.aim_delay(4), EnemyCombatRules.aim_delay(0), "later enemies stagger their reaction slightly")
	assert_in_delta(EnemyCombatRules.aim_delay(5), EnemyCombatRules.aim_delay(0), 0.0001, "delay pattern stays bounded and deterministic")
	assert_eq(EnemyCombatRules.burst_count("german_soldier"), 1)
	assert_eq(EnemyCombatRules.burst_count("german_sergeant"), 2)
	assert_eq(EnemyCombatRules.burst_count("german_machine_gunner"), 3)
	assert_greater(
		EnemyCombatRules.burst_cooldown(0, "german_machine_gunner"),
		EnemyCombatRules.burst_cooldown(0, "german_soldier"),
		"support weapons should have a longer recovery between bursts"
	)
	assert_greater(EnemyCombatRules.burst_cooldown(2, "german_soldier"), EnemyCombatRules.burst_cooldown(0, "german_soldier"))
	assert_in_delta(EnemyCombatRules.effective_range(4.0), 12.0, 0.0001)
	assert_in_delta(EnemyCombatRules.effective_range(60.0), EnemyCombatRules.MAX_EFFECTIVE_RANGE, 0.0001)

	var close := EnemyCombatRules.hit_chance(4.0, 8.0, false, false, false)
	var far := EnemyCombatRules.hit_chance(11.5, 8.0, false, false, false)
	assert_greater(close, far, "distance should reduce enemy accuracy")
	assert_greater_equal(close, EnemyCombatRules.MIN_HIT_CHANCE)
	assert_less_equal(close, EnemyCombatRules.MAX_HIT_CHANCE)
	assert_less_equal(EnemyCombatRules.hit_chance(0.0, 99.0, false, false, false), EnemyCombatRules.MAX_HIT_CHANCE)
	assert_greater_equal(
		EnemyCombatRules.hit_chance(99.0, 8.0, true, true, true),
		EnemyCombatRules.MIN_HIT_CHANCE,
		"hit chance must remain bounded for a moving/crouched target at max range"
	)
	var moving := EnemyCombatRules.hit_chance(4.0, 8.0, true, false, false)
	var crouched := EnemyCombatRules.hit_chance(4.0, 8.0, false, true, false)
	var sprinting := EnemyCombatRules.hit_chance(4.0, 8.0, false, false, true)
	assert_less(moving, close, "moving targets should be harder to hit")
	assert_less(crouched, close, "crouched targets should be harder to hit")
	assert_less(sprinting, moving, "sprinting should be harder to hit than a normal run")

	assert_less(EnemyCombatRules.damage_scale(11.0, 8.0), EnemyCombatRules.damage_scale(2.0, 8.0))
	assert_eq(EnemyCombatRules.scaled_damage(10, 2.0, 8.0), 10)
	assert_greater_equal(EnemyCombatRules.scaled_damage(10, 11.5, 8.0), 6)

	var hit := EnemyCombatRules.resolve_shot(0.0, 4.0, 8.0, false, false, false, 15)
	assert_true(bool(hit["hit"]))
	assert_eq(int(hit["damage"]), 15)
	var miss := EnemyCombatRules.resolve_shot(0.999, 4.0, 8.0, false, false, false, 15)
	assert_false(bool(miss["hit"]))
	assert_eq(int(miss["damage"]), 0)
	assert_eq(EnemyCombatRules.resolve_shot(0.0, 4.0, 8.0, false, false, false, 15), hit, "resolution must be deterministic")
	var chance := EnemyCombatRules.hit_chance(4.0, 8.0, false, false, false)
	var boundary_miss := EnemyCombatRules.resolve_shot(chance + 0.001, 4.0, 8.0, false, false, false, 15)
	assert_false(bool(boundary_miss["hit"]), "a roll above the computed chance must miss")


func test_enemy_attack_telegraphs_rolls_accuracy_bursts_and_cancels() -> void:
	var saved := _save_gamestate()
	var merc := _setup_active_merc(100)
	var mission: Variant = _make_attack_mission(7)
	var enemy := _make_enemy(0)
	var pos := Vector3(0.0, 0.0, -6.0)
	var dir := Vector3(0.0, 0.0, 1.0)

	# First engaged tick only starts the telegraph; no instant damage.
	mission._update_enemy_attack(enemy, null, pos, 6.0, dir, true, 0.016)
	assert_true(bool(enemy["aiming"]), "enemy should shoulder/aim before firing")
	assert_in_delta(float(enemy["aim_timer"]), EnemyCombatRules.aim_delay(0), 0.001)
	assert_eq(GameState.mission_hp, 100, "telegraph must not deal damage on the first tick")

	# Losing engagement/LOS cancels the prepared shot.
	mission._update_enemy_attack(enemy, null, pos, 6.0, dir, false, 0.016)
	assert_false(bool(enemy["aiming"]))
	assert_in_delta(float(enemy["aim_timer"]), 0.0, 0.001)
	assert_eq(int(enemy["burst_left"]), 0)

	# Finishing the aim delay resolves one deterministic accuracy roll.
	enemy["fire_cooldown"] = 0.0
	mission._update_enemy_attack(enemy, null, pos, 6.0, dir, true, 0.016)
	var aim_delay := float(enemy["aim_timer"])
	assert_greater(aim_delay, 0.0)
	var probe := RandomNumberGenerator.new()
	probe.seed = 7
	var roll := probe.randf()
	var expected := EnemyCombatRules.resolve_shot(roll, 6.0, 8.0, false, false, false, 10)
	mission._update_enemy_attack(enemy, null, pos, 6.0, dir, true, aim_delay + 0.001)
	assert_eq(GameState.mission_hp, 100 - int(expected["damage"]), "enemy shot should use the deterministic accuracy roll")
	if bool(expected["hit"]):
		assert_true(str(mission._hit_feedback).contains("fired"), "confirmed enemy hit should feed back")
	else:
		assert_eq(str(mission._hit_feedback), "", "missed enemy shot must not show hit feedback")
	assert_false(bool(enemy["aiming"]))
	assert_in_delta(float(enemy["burst_left"]), 0.0, 0.001)
	assert_greater(float(enemy["fire_cooldown"]), 2.0, "single-shot defender should recover before re-aiming")

	# Burst weapon fires follow-up rounds on cadence without an instant re-aim.
	mission._rng.seed = 9
	mission._player_hit_invuln = 0.0
	GameState.mission_hp = 100
	mission._hit_feedback = ""
	var sergeant := _make_enemy(1, "german_sergeant", 10.0, 12)
	mission._update_enemy_attack(sergeant, null, pos, 6.0, dir, true, 0.016)
	var sergeant_aim := float(sergeant["aim_timer"])
	var burst_probe := RandomNumberGenerator.new()
	burst_probe.seed = 9
	var first_roll := burst_probe.randf()
	mission._update_enemy_attack(sergeant, null, pos, 6.0, dir, true, sergeant_aim + 0.001)
	assert_true(bool(sergeant["aiming"]))
	assert_eq(int(sergeant["burst_left"]), 1, "sergeant should queue one follow-up shot")
	assert_in_delta(float(sergeant["fire_cooldown"]), EnemyCombatRules.INTRA_BURST_INTERVAL, 0.001)
	var after_first_health := GameState.mission_hp
	var first_expected := EnemyCombatRules.resolve_shot(first_roll, 6.0, 10.0, false, false, false, 12)
	if bool(first_expected["hit"]):
		assert_eq(after_first_health, 100 - int(first_expected["damage"]))
	# Cooldown blocks an immediate extra shot.
	mission._update_enemy_attack(sergeant, null, pos, 6.0, dir, true, 0.05)
	assert_eq(GameState.mission_hp, after_first_health)
	assert_eq(int(sergeant["burst_left"]), 1)
	mission._update_enemy_attack(sergeant, null, pos, 6.0, dir, true, EnemyCombatRules.INTRA_BURST_INTERVAL + 0.001)
	assert_eq(int(sergeant["burst_left"]), 0)
	assert_false(bool(sergeant["aiming"]))
	assert_greater(float(sergeant["fire_cooldown"]), 2.0, "burst completion should trigger a long recovery")

	# Contact damage remains distinct from ranged fire.
	GameState.mission_hp = 100
	mission._player_hit_invuln = 0.0
	mission._apply_player_contact_damage(0.1, enemy)
	assert_eq(GameState.mission_hp, 90)
	mission.free()
	_restore_gamestate(saved)


func test_enemy_world_labels_are_conditional_and_hide_when_dead() -> void:
	var saved := _save_gamestate()
	var old_contract := GameState.active_contract
	GameState.active_contract = ContractData.new("wwii_patrol", "wwii", false, "wwii_patrol")
	var mission: Variant = MissionScript.new()
	mission._mission_def = ContentService.new().get_mission("wwii_patrol")
	mission._ensure_layout()
	mission._spawn_enemy(0, Vector3(0.0, 0.0, 0.0), "german_soldier")
	assert_eq(mission._enemies.size(), 1)
	var enemy: Dictionary = mission._enemies[0]
	var label := enemy.get("label") as Label3D
	var hp_bar := enemy.get("hp_bar") as MeshInstance3D
	var glint := enemy.get("aim_glint") as MeshInstance3D
	assert_is_not_null(label)
	assert_is_not_null(hp_bar)
	assert_is_not_null(glint, "enemies should carry a small aim telegraph glint")
	if label != null:
		assert_false(label.visible, "enemy label starts hidden to avoid garrison clutter")
	if hp_bar != null:
		assert_false(hp_bar.visible, "enemy health bar starts hidden")
	if glint != null:
		assert_false(glint.visible, "aim telegraph starts hidden")

	var player := CharacterBody3D.new()
	player.position = Vector3.ZERO
	mission.add_child(player)
	mission._player = player
	mission._player_state_by_peer[1] = "alive"
	var camera := Camera3D.new()
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	mission.add_child(camera)
	mission._camera = camera
	var enemy_node := enemy.get("node") as Node3D

	# Aiming at a living defender reveals a distance-scaled label.
	enemy_node.position = Vector3(0.0, 0.0, -10.0)
	mission._update_enemy_labels(0.016)
	if label != null:
		assert_true(label.visible, "aimed-at enemy should show its label")
		assert_less(label.scale.x, 1.0, "label should shrink with distance")
	if hp_bar != null:
		assert_true(hp_bar.visible)

	# Looking away with no damage hides it again.
	enemy_node.position = Vector3(0.0, 0.0, 10.0)
	mission._update_enemy_labels(0.016)
	if label != null:
		assert_false(label.visible, "unexplained labels hidden when not aimed/nearby")
	if hp_bar != null:
		assert_false(hp_bar.visible)

	# Damage reveals the label briefly even when not aimed at.
	mission._apply_enemy_damage_with_zone(0, 40, true, 20, "torso")
	assert_greater(float(enemy.get("damage_label_timer", 0.0)), 0.0)
	mission._update_enemy_labels(0.016)
	if label != null:
		assert_true(label.visible, "recently damaged enemy shows its label")
		assert_true(label.text.contains("HP 40/60"))
	if hp_bar != null:
		assert_true(hp_bar.visible)
	# Timer expires and the label clears.
	mission._update_enemy_labels(MissionHudScript.ENEMY_LABEL_HOLD + 0.5)
	if label != null:
		assert_false(label.visible, "damage label should fade out after its hold timer")
	if hp_bar != null:
		assert_false(hp_bar.visible)

	# Death hides label, bar and node immediately.
	mission._apply_enemy_damage_with_zone(0, 0, false, 999, "torso")
	if label != null:
		assert_false(label.visible)
	if hp_bar != null:
		assert_false(hp_bar.visible)
	assert_false(enemy_node.visible)
	mission.free()
	GameState.active_contract = old_contract
	_restore_gamestate(saved)


func test_enemy_label_state_pure_helper_and_aim_cone() -> void:
	var hidden := MissionHudScript.enemy_label_state(false, 2.0, true, 5.0, true)
	assert_false(bool(hidden["visible"]))
	var no_los := MissionHudScript.enemy_label_state(true, 2.0, true, 5.0, false)
	assert_false(bool(no_los["visible"]), "labels should not render through walls")
	var far := MissionHudScript.enemy_label_state(true, 0.0, false, 60.0, true)
	assert_false(bool(far["visible"]))
	var aimed := MissionHudScript.enemy_label_state(true, 0.0, true, 18.0, true)
	assert_true(bool(aimed["visible"]))
	assert_in_delta(float(aimed["alpha"]), 1.0, 0.001)
	assert_less(float(aimed["scale"]), 1.0)
	var fading := MissionHudScript.enemy_label_state(true, 0.35, false, 12.0, true)
	assert_true(bool(fading["visible"]))
	assert_in_delta(float(fading["alpha"]), 0.5, 0.001, "damage hold timer should fade out smoothly")
	var expired := MissionHudScript.enemy_label_state(true, 0.0, false, 12.0, true)
	assert_false(bool(expired["visible"]))
	var near := MissionHudScript.enemy_label_state(true, 0.0, false, 4.0, true)
	assert_true(bool(near["visible"]), "very close enemies keep a readable label")
	var close_aim := MissionHudScript.enemy_aimed_at(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.05, -10.0), 10.0)
	assert_true(close_aim)
	var off_aim := MissionHudScript.enemy_aimed_at(Vector3(0.0, 0.0, -1.0), Vector3(5.0, 0.0, -10.0), 11.2)
	assert_false(off_aim)
	assert_false(MissionHudScript.enemy_aimed_at(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, -60.0), 60.0))


func test_sprint_fire_delay_queues_shot_and_semi_auto_does_not_hold_fire() -> void:
	var saved := _save_gamestate()
	_setup_active_merc(100)
	GameState.active_contract = ContractData.new("wwii_patrol", "wwii", false, "wwii_patrol")
	var mission: Variant = MissionScript.new()
	mission._rng.seed = 5
	mission._camera = Camera3D.new()
	mission._camera.position = Vector3.ZERO
	mission._camera.rotation = Vector3.ZERO
	mission.add_child(mission._camera)
	mission._player_state_by_peer[1] = "alive"
	mission._setup_weapon()
	assert_eq(mission._weapon_id, "rifle_m24")
	assert_false(mission._weapon_automatic)
	mission._weapon_pose = {"kick": 0.1}

	mission._sprinting = true
	mission._shoot()
	assert_eq(mission._ammo_in_mag, 8, "sprinting must delay the shot instead of firing immediately")
	assert_true(mission._projectiles.is_empty())
	assert_false(mission._sprinting, "attempting to fire should lower sprint")
	assert_in_delta(mission._sprint_fire_delay, MissionScript.SPRINT_FIRE_DELAY, 0.0001)
	assert_true(mission._queued_shot)

	mission._tick_fire_control(0.01)
	assert_eq(mission._ammo_in_mag, 8, "shot stays queued during the sprint-to-fire recovery")
	mission._tick_fire_control(MissionScript.SPRINT_FIRE_DELAY)
	assert_eq(mission._ammo_in_mag, 7, "queued shot fires once the weapon is ready")
	assert_eq(mission._projectiles.size(), 1)
	assert_false(mission._queued_shot)
	assert_greater(mission._fire_cooldown, 0.0)

	# Holding the trigger with a semi-automatic rifle cannot auto-fire.
	mission._ammo_in_mag = 8
	mission._fire_cooldown = 0.0
	mission._trigger_held = true
	mission._update_auto_fire()
	assert_eq(mission._ammo_in_mag, 8, "semi-auto weapons require a fresh press per shot")
	assert_eq(mission._projectiles.size(), 1)

	# The automatic machine gun does sustain fire while held.
	mission._weapon_id = "mg_browning"
	mission._weapon_params = {}
	mission._weapon_pose = {"kick": 0.1}
	mission._fire_rate = 0.05
	mission._magazine_size = 20
	mission._ammo_in_mag = 20
	mission._reload_remaining = 0.0
	mission._trigger_held = true
	mission._update_auto_fire()
	assert_eq(mission._ammo_in_mag, 19, "automatic weapons fire while the trigger is held")
	assert_eq(mission._projectiles.size(), 2)

	# Reloading clears any pending sprint shot and blocks firing.
	mission._trigger_held = false
	mission._reload_remaining = 0.0
	mission._fire_cooldown = 0.0
	mission._ammo_in_mag = 4
	mission._sprinting = true
	mission._sprint_fire_delay = 0.0
	mission._shoot()
	assert_true(mission._queued_shot)
	mission._start_reload()
	assert_true(mission._reload_remaining > 0.0)
	assert_false(mission._queued_shot, "starting a reload cancels the pending shot")
	var ammo_before: int = int(mission._ammo_in_mag)
	var projectiles_before: int = mission._projectiles.size()
	mission._tick_fire_control(1.0)
	assert_eq(mission._ammo_in_mag, ammo_before, "no round is consumed while reloading")
	assert_eq(mission._projectiles.size(), projectiles_before)
	mission.free()
	_restore_gamestate(saved)


func test_client_bleedout_display_counts_down_without_authoritative_death() -> void:
	var mission: Variant = MissionScript.new()
	mission._player_state_by_peer = {1: "downed", 2: "alive"}
	mission._player_bleedout_by_peer = {1: 20.0, 2: 0.0}
	mission._player_hp_by_peer = {1: 0, 2: 100}
	mission._tick_bleedout_display(2.5)
	assert_in_delta(float(mission._player_bleedout_by_peer[1]), 17.5, 0.001, "client displays host-authoritative bleedout countdown")
	assert_eq(str(mission._player_state_by_peer[1]), "downed")
	mission._tick_bleedout_display(30.0)
	assert_in_delta(float(mission._player_bleedout_by_peer[1]), 0.0, 0.001)
	assert_eq(str(mission._player_state_by_peer[1]), "downed", "clients never finalize death; host state remains authoritative")
	mission.free()
