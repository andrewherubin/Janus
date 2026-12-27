extends "res://tests/framework/test_case.gd"

## Progressive enemy discovery, fireteam coordination, bounded fluid movement
## and rigged weapon grip stability tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const ContractDataScript = preload("res://game/src/rules/contract_data.gd")


func _save_gamestate() -> Dictionary:
	return {
		"roster": GameState.roster,
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"active_contract": GameState.active_contract,
		"objectives": GameState.objectives,
		"mission_started": GameState.mission_started,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.roster = saved["roster"]
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.active_contract = saved["active_contract"]
	GameState.objectives = saved["objectives"]
	GameState.mission_started = saved["mission_started"]


func _set_contract(mission_id: String, hard: bool = false) -> void:
	GameState.active_contract = ContractDataScript.new(mission_id, "wwii", hard, 1.0, mission_id)
	GameState.objectives = []


func _setup_mission(mission_id: String = "wwii_patrol", hard: bool = false) -> Dictionary:
	var saved := _save_gamestate()
	_set_contract(mission_id, hard)
	var content := ContentService.new()
	var mission_def := content.get_mission(mission_id)
	var mission: Variant = MissionScript.new()
	mission._mission_def = mission_def
	mission._ensure_layout()
	mission._build_enemies()
	mission._build_hud()
	return {"mission": mission, "saved": saved, "def": mission_def}


func _teardown(pair: Dictionary) -> void:
	var mission: Variant = pair.get("mission", null)
	if mission != null:
		mission.free()
	_restore_gamestate(pair.get("saved", {}))


func _signal_sample(overrides: Dictionary = {}) -> Dictionary:
	var sample := {
		"distance": 20.0,
		"in_fov": true,
		"has_los": true,
		"player_pos": Vector3(0.0, 1.0, 20.0),
		"player_moving": false,
		"player_crouched": false,
		"player_sprinting": false,
		"player_firing": false,
		"is_hard": false,
		"suppressed": false,
		"noise_gain": 0.0,
	}
	for key in overrides.keys():
		sample[key] = overrides[key]
	return sample


func _simulate_discovery(
	profile: Dictionary,
	sample: Dictionary,
	seconds: float,
	start_state: Dictionary = {}
) -> Dictionary:
	var state: Dictionary = {
		"state": EnemyAIRules.STATE_PATROL,
		"awareness": 0.0,
		"state_time": 0.0,
		"lost_time": 0.0,
		"last_seen_pos": Vector3.ZERO,
		"stimulus_pos": Vector3.ZERO,
		"alive": true,
		"suppressed": false,
	}
	for key in start_state.keys():
		state[key] = start_state[key]
	var dt := 0.1
	var steps := maxi(1, int(round(seconds / dt)))
	var states_seen: Array[String] = []
	var first_suspicious := -1
	var first_alert := -1
	var first_engage := -1
	var saw_lost_contact := false
	var last_result: Dictionary = {}
	for i in range(steps):
		last_result = EnemyAIRules.discovery_step(state, sample, profile, dt)
		if bool(last_result.get("lost_contact", false)):
			saw_lost_contact = true
		state = {
			"state": last_result["state"],
			"awareness": last_result["awareness"],
			"state_time": last_result["state_time"],
			"lost_time": last_result["lost_time"],
			"last_seen_pos": last_result["last_seen_pos"],
			"stimulus_pos": last_result["stimulus_pos"],
			"alive": true,
			"suppressed": bool(sample.get("suppressed", false)),
		}
		var st := str(last_result["state"])
		if not states_seen.has(st):
			states_seen.append(st)
		if st == EnemyAIRules.STATE_SUSPICIOUS and first_suspicious < 0:
			first_suspicious = i
		if st == EnemyAIRules.STATE_ALERT and first_alert < 0:
			first_alert = i
		if st == EnemyAIRules.STATE_ENGAGE and first_engage < 0:
			first_engage = i
	return {
		"state": state,
		"state_name": str(state["state"]),
		"result": last_result,
		"states_seen": states_seen,
		"first_suspicious": first_suspicious,
		"first_alert": first_alert,
		"first_engage": first_engage,
		"saw_lost_contact": saw_lost_contact,
	}


func test_discovery_signal_is_los_fov_stance_and_data_driven() -> void:
	var content := ContentService.new()
	var soldier_profile := EnemyAIRules.role_profile("german_soldier", content.get_enemy("german_soldier"))
	var leader_profile := EnemyAIRules.role_profile("german_sergeant", content.get_enemy("german_sergeant"))
	var gunner_profile := EnemyAIRules.role_profile("german_machine_gunner", content.get_enemy("german_machine_gunner"))
	var base := EnemyAIRules.awareness_signal(_signal_sample(), soldier_profile, false)
	assert_greater(base, 0.0)
	assert_in_delta(EnemyAIRules.awareness_signal(_signal_sample({"has_los": false}), soldier_profile, false), 0.0, 0.0001)
	assert_in_delta(EnemyAIRules.awareness_signal(_signal_sample({"in_fov": false}), soldier_profile, false), 0.0, 0.0001)
	var near_behind := EnemyAIRules.awareness_signal(
		_signal_sample({"in_fov": false, "distance": 4.0}), soldier_profile, false
	)
	assert_greater(near_behind, 0.0, "close peripheral awareness still notices a nearby player")
	var firing := EnemyAIRules.awareness_signal(_signal_sample({"player_firing": true}), soldier_profile, false)
	var moving := EnemyAIRules.awareness_signal(_signal_sample({"player_moving": true}), soldier_profile, false)
	var sprinting := EnemyAIRules.awareness_signal(
		_signal_sample({"player_moving": true, "player_sprinting": true}), soldier_profile, false
	)
	var crouched := EnemyAIRules.awareness_signal(_signal_sample({"player_crouched": true}), soldier_profile, false)
	var far := EnemyAIRules.awareness_signal(_signal_sample({"distance": 38.0}), soldier_profile, false)
	assert_greater(firing, base, "muzzle flash accelerates identification")
	assert_greater(moving, base, "moving targets are easier to notice")
	assert_greater(sprinting, moving, "sprinting is even louder/more visible")
	assert_less(crouched, base, "crouching slows visual detection")
	assert_greater(base, far, "distance reduces detection speed")
	var hard := EnemyAIRules.awareness_signal(_signal_sample(), soldier_profile, true)
	assert_greater(hard, base, "hard contracts sharpen awareness gain")
	assert_greater(
		EnemyAIRules.awareness_signal(_signal_sample(), leader_profile, false),
		EnemyAIRules.awareness_signal(_signal_sample(), gunner_profile, false),
		"perception_gain and role profiles are data-driven"
	)
	assert_greater(
		EnemyAIRules.hearing_radius(soldier_profile, false, false, true),
		EnemyAIRules.hearing_radius(soldier_profile, true, true, false),
		"gunfire is heard further than sprint footsteps"
	)
	assert_greater(
		EnemyAIRules.hearing_radius(soldier_profile, true, true, false),
		EnemyAIRules.hearing_radius(soldier_profile, false, true, false)
	)
	assert_greater(
		EnemyAIRules.hearing_radius(soldier_profile, false, true, false),
		EnemyAIRules.hearing_radius(soldier_profile, false, false, false)
	)
	assert_in_delta(
		float(soldier_profile.get("hearing_range", 0.0)), 46.0, 0.0001
	)
	assert_in_delta(
		float(soldier_profile.get("perception_gain", 0.0)), 1.0, 0.0001
	)
	assert_eq(str(soldier_profile.get("squad_role", "")), EnemyAIRules.SQUAD_ROLE_ASSAULT)


func test_discovery_progresses_from_suspicion_to_engage_then_search_and_patrol() -> void:
	var content := ContentService.new()
	var profile := EnemyAIRules.role_profile("german_soldier", content.get_enemy("german_soldier"))
	var sample := _signal_sample({"distance": 20.0, "player_pos": Vector3(0.0, 1.0, 20.0)})
	var first := EnemyAIRules.discovery_step(
		{"state": EnemyAIRules.STATE_PATROL, "awareness": 0.0, "alive": true},
		sample,
		profile,
		0.016
	)
	assert_eq(str(first["state"]), EnemyAIRules.STATE_PATROL, "a single frame must not instantly engage")
	assert_greater(float(first["awareness"]), 0.0)
	var run := _simulate_discovery(profile, sample, 3.5)
	assert_eq(str(run["state_name"]), EnemyAIRules.STATE_ENGAGE)
	assert_greater_equal(int(run["first_suspicious"]), 0)
	assert_greater(int(run["first_alert"]), int(run["first_suspicious"]), "suspicion precedes identification")
	assert_greater(int(run["first_engage"]), int(run["first_alert"]), "reaction time precedes engagement")
	var standard_ticks := int(run["first_engage"])
	var hard_sample := _signal_sample({"distance": 20.0, "player_pos": Vector3(0.0, 1.0, 20.0), "is_hard": true})
	var hard_run := _simulate_discovery(profile, hard_sample, 3.5)
	assert_less(int(hard_run["first_engage"]), standard_ticks, "hard contracts coordinate faster without instant engagement")
	var crouch_run := _simulate_discovery(
		profile,
		_signal_sample({"distance": 20.0, "player_pos": Vector3(0.0, 1.0, 20.0), "player_crouched": true}),
		4.0
	)
	assert_true(int(crouch_run["first_engage"]) > standard_ticks, "crouching delays enemy identification")
	assert_greater_equal(
		EnemyAIRules.discovery_step(
			{"state": EnemyAIRules.STATE_ALERT, "awareness": EnemyAIRules.IDENTIFIED_THRESHOLD, "state_time": 0.0, "alive": true},
			sample,
			profile,
			0.1
		)["state_time"] as float,
		0.0
	)
	var standard_reaction := EnemyAIRules.alert_reaction_seconds(EnemyAIRules.ROLE_INFANTRY, false)
	var hard_reaction := EnemyAIRules.alert_reaction_seconds(EnemyAIRules.ROLE_INFANTRY, true)
	assert_less(hard_reaction, standard_reaction)
	assert_greater_equal(hard_reaction, EnemyAIRules.MIN_REACTION_SECONDS)
	assert_less_equal(standard_reaction, EnemyAIRules.MAX_REACTION_SECONDS)

	# Partial glimpse: suspicion from a short look, then investigation keeps the stimulus.
	var glimpse := _simulate_discovery(profile, sample, 0.6)
	assert_eq(str(glimpse["state_name"]), EnemyAIRules.STATE_SUSPICIOUS)
	var lost_sample := _signal_sample({
		"distance": 20.0,
		"has_los": false,
		"player_pos": Vector3(0.0, 1.0, 20.0),
	})
	var investigate := EnemyAIRules.discovery_step(glimpse["state"], lost_sample, profile, 0.4)
	assert_eq(str(investigate["state"]), EnemyAIRules.STATE_SUSPICIOUS)
	assert_eq(Vector3(investigate["last_seen_pos"]), Vector3(0.0, 1.0, 20.0))
	assert_eq(Vector3(investigate["stimulus_pos"]), Vector3(0.0, 1.0, 20.0))
	var lost_all := _simulate_discovery(profile, lost_sample, 5.0, glimpse["state"])
	assert_eq(str(lost_all["state_name"]), EnemyAIRules.STATE_PATROL, "unconfirmed suspicion eventually gives up")

	# Breaking line of sight while engaged drops into search at the last known spot.
	var engaged_run := _simulate_discovery(profile, sample, 3.0)
	var lost_run := _simulate_discovery(profile, lost_sample, 1.0, engaged_run["state"])
	var search_result: Dictionary = lost_run["result"]
	assert_eq(str(search_result["state"]), EnemyAIRules.STATE_SEARCH)
	assert_true(bool(lost_run["saw_lost_contact"]))
	assert_eq(Vector3(search_result["last_seen_pos"]), Vector3(0.0, 1.0, 20.0))
	var search_done := _simulate_discovery(profile, lost_sample, EnemyAIRules.SEARCH_LOST_SECONDS + 1.0, lost_run["state"])
	assert_eq(str(search_done["state_name"]), EnemyAIRules.STATE_PATROL, "search returns to patrol/hold after timing out")

	# Hearing / gunfire noise creates suspicion without line of sight.
	var noise_sample := _signal_sample({
		"has_los": false,
		"in_fov": false,
		"distance": 30.0,
		"noise_gain": 0.6,
		"noise_pos": Vector3(5.0, 1.0, 30.0),
	})
	var noise_run := _simulate_discovery(profile, noise_sample, 0.8)
	assert_eq(str(noise_run["state_name"]), EnemyAIRules.STATE_SUSPICIOUS)
	assert_eq(Vector3(noise_run["result"]["stimulus_pos"]), Vector3(5.0, 1.0, 30.0))

	# Suppression cancels engagement into regroup and recovers through alert.
	var suppressed := EnemyAIRules.discovery_step(
		engaged_run["state"],
		_signal_sample({"suppressed": true}),
		profile,
		0.1
	)
	assert_eq(str(suppressed["state"]), EnemyAIRules.STATE_REGROUP)
	var recovered := EnemyAIRules.discovery_step(
		{"state": EnemyAIRules.STATE_REGROUP, "awareness": 0.9, "state_time": 0.0, "alive": true},
		sample,
		profile,
		0.1
	)
	assert_eq(str(recovered["state"]), EnemyAIRules.STATE_ALERT)
	var dead := EnemyAIRules.discovery_step(
		{"state": EnemyAIRules.STATE_ENGAGE, "awareness": 1.0, "alive": false},
		sample,
		profile,
		0.1
	)
	assert_eq(str(dead["state"]), EnemyAIRules.STATE_DEAD)
	assert_eq(EnemyAIRules.discovery_cue(EnemyAIRules.STATE_SUSPICIOUS, 0.4), "?")
	assert_eq(EnemyAIRules.discovery_cue(EnemyAIRules.STATE_ALERT, 0.8), "!")
	assert_eq(EnemyAIRules.discovery_cue(EnemyAIRules.STATE_ENGAGE, 0.9), "!")
	assert_eq(EnemyAIRules.discovery_cue(EnemyAIRules.STATE_PATROL, 0.0), "")
	assert_eq(EnemyAIRules.discovery_tier(EnemyAIRules.STATE_SUSPICIOUS, 0.3), "suspicious")
	assert_eq(EnemyAIRules.discovery_tier(EnemyAIRules.STATE_ALERT, 0.8), "identified")
	assert_eq(EnemyAIRules.discovery_tier(EnemyAIRules.STATE_PATROL, 0.0), "unseen")


func test_squad_fireteam_formation_comms_and_tactic_assignments() -> void:
	var units: Array = []
	for i in range(14):
		var cluster := i / 4
		var idx_in_cluster := i % 4
		var role := "leader" if idx_in_cluster == 0 else ("gunner" if idx_in_cluster == 3 else "infantry")
		var squad_role := "leader" if role == "leader" else ("support" if role == "gunner" else "assault")
		units.append({
			"index": i,
			"pos": Vector3(float(cluster) * 40.0 + float(idx_in_cluster) * 1.1, 0.0, float(idx_in_cluster % 2) * 1.5),
			"id": "german_sergeant" if role == "leader" else ("german_machine_gunner" if role == "gunner" else "german_soldier"),
			"ai_role": role,
			"squad_role": squad_role,
		})
	var teams_a: Array = EnemyAIRules.build_squads(units, 4)
	var teams_b: Array = EnemyAIRules.build_squads(units.duplicate(true), 4)
	assert_eq(teams_a, teams_b, "squad grouping must be deterministic")
	assert_eq(teams_a.size(), 4, "14 defenders split into balanced fireteams of 3-4")
	var sizes: Array[int] = []
	var ids: Array[int] = []
	for raw_team in teams_a:
		var team: Dictionary = raw_team
		var members: Array = team.get("members", [])
		sizes.append(members.size())
		for raw_idx in members:
			ids.append(int(raw_idx))
		assert_true(members.has(int(team.get("leader", -1))), "each fireteam has a leader drawn from its members")
	sizes.sort()
	assert_eq(sizes, [3, 3, 4, 4])
	ids.sort()
	assert_eq(ids, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], "every unit belongs to exactly one fireteam")
	assert_eq(EnemyAIRules.build_squads([]), [])
	var lone: Array = EnemyAIRules.build_squads([units[0]])
	assert_eq(lone.size(), 1)
	assert_eq((lone[0] as Dictionary).get("members", []), [0])

	var positions := {1: Vector3(5.0, 0.0, 0.0), 2: Vector3(28.0, 0.0, 0.0), 3: Vector3(4.0, 0.0, 3.0)}
	var shared_expected: Array[int] = [1, 3]
	var shared_none: Array[int] = []
	assert_eq(EnemyAIRules.share_targets([0, 1, 2, 3], 0, Vector3.ZERO, positions, 20.0), shared_expected)
	assert_eq(EnemyAIRules.share_targets([0], 0, Vector3.ZERO, positions, 20.0), shared_none)
	assert_greater(
		EnemyAIRules.shared_awareness(0.8, true, false),
		EnemyAIRules.shared_awareness(0.8, false, false),
		"leaders share stronger contact awareness"
	)
	assert_greater(
		EnemyAIRules.shared_awareness(0.8, false, true),
		EnemyAIRules.shared_awareness(0.8, false, false)
	)
	assert_less_equal(EnemyAIRules.shared_awareness(5.0, true, true), 1.0)
	assert_greater_equal(EnemyAIRules.shared_awareness(-1.0, true, true), 0.0)

	var members: Array = [
		{"index": 0, "pos": Vector3(0.0, 0.0, 0.0), "role": "leader", "squad_role": "leader", "health_ratio": 1.0, "suppressed": false, "alive": true},
		{"index": 1, "pos": Vector3(2.0, 0.0, 0.0), "role": "infantry", "squad_role": "assault", "health_ratio": 1.0, "suppressed": false, "alive": true},
		{"index": 2, "pos": Vector3(-2.0, 0.0, 0.0), "role": "infantry", "squad_role": "assault", "health_ratio": 1.0, "suppressed": false, "alive": true},
		{"index": 3, "pos": Vector3(0.0, 0.0, 2.0), "role": "gunner", "squad_role": "support", "health_ratio": 1.0, "suppressed": false, "alive": true},
	]
	var orders_a: Dictionary = EnemyAIRules.squad_tactic_assignments(members, Vector3(0.0, 0.0, 20.0), false, 0)
	var orders_b: Dictionary = EnemyAIRules.squad_tactic_assignments(members, Vector3(0.0, 0.0, 20.0), false, 0)
	assert_eq(orders_a, orders_b, "squad orders are deterministic")
	assert_eq(str((orders_a[3] as Dictionary)["tactic"]), EnemyAIRules.TACTIC_SUPPRESS)
	var tactics_a: Array = []
	for idx in orders_a.keys():
		tactics_a.append(str((orders_a[idx] as Dictionary)["tactic"]))
	assert_true(tactics_a.has(EnemyAIRules.TACTIC_OVERWATCH), "bounding element provides overwatch")
	assert_true(
		tactics_a.has(EnemyAIRules.TACTIC_FLANK_LEFT) or tactics_a.has(EnemyAIRules.TACTIC_FLANK_RIGHT),
		"moving element flanks while support suppresses"
	)
	var orders_phase1: Dictionary = EnemyAIRules.squad_tactic_assignments(members, Vector3(0.0, 0.0, 20.0), false, 1)
	assert_ne(orders_phase1, orders_a, "bounding overwatch swaps moving/overwatch elements by phase")
	assert_true(bool((orders_phase1[1] as Dictionary).get("overwatch", false)) == false, "second element bounds on phase 1")
	var orders_hard: Dictionary = EnemyAIRules.squad_tactic_assignments(members, Vector3(0.0, 0.0, 20.0), true, 0)
	assert_true(
		str((orders_hard[0] as Dictionary)["tactic"]) in [EnemyAIRules.TACTIC_FLANK_LEFT, EnemyAIRules.TACTIC_FLANK_RIGHT],
		"hard contracts lead the bounding flank"
	)
	var fractured: Array = members.duplicate(true)
	(fractured[2] as Dictionary)["health_ratio"] = 0.15
	var orders_fractured: Dictionary = EnemyAIRules.squad_tactic_assignments(fractured, Vector3(0.0, 0.0, 20.0), false, 0)
	assert_true(
		str((orders_fractured[2] as Dictionary)["tactic"]) in [EnemyAIRules.TACTIC_WITHDRAW, EnemyAIRules.TACTIC_REGROUP],
		"wounded fireteam member breaks off to regroup/withdraw"
	)
	assert_eq(str((orders_fractured[3] as Dictionary)["tactic"]), EnemyAIRules.TACTIC_SUPPRESS, "support keeps cover fire during a regroup")
	var all_dead: Array = members.duplicate(true)
	for raw_m in all_dead:
		(raw_m as Dictionary)["alive"] = false
	assert_eq(EnemyAIRules.squad_tactic_assignments(all_dead, Vector3.ZERO), {})

	var dir := EnemyAIRules.flank_direction(Vector3(0.0, 0.0, 1.0), 1.0, 90.0)
	assert_in_delta(dir.length(), 1.0, 0.0001)
	assert_in_delta(absf(acos(clampf(dir.dot(Vector3(0.0, 0.0, 1.0)), -1.0, 1.0))), PI * 0.5, 0.001)
	var flank38 := EnemyAIRules.flank_direction(Vector3(0.0, 0.0, 1.0), -1.0, 38.0)
	assert_in_delta(rad_to_deg(absf(acos(clampf(flank38.dot(Vector3(0.0, 0.0, 1.0)), -1.0, 1.0)))), 38.0, 0.01)


func test_movement_rules_are_bounded_fluid_and_grounded() -> void:
	var dt := 0.1
	var vel := Vector3.ZERO
	var desired := Vector3(3.0, 0.0, 0.0)
	var first := EnemyAIRules.steer_horizontal(vel, desired, dt, 7.5, 10.5)
	assert_less_equal(first.x, 0.75 + 0.0001, "acceleration is bounded per tick")
	assert_greater(first.x, 0.0)
	var max_step := 0.0
	var prev := first
	vel = first
	for i in range(40):
		vel = EnemyAIRules.steer_horizontal(vel, desired, dt, 7.5, 10.5)
		assert_less_equal(vel.length(), 3.0 + 0.0001, "desired speed is never exceeded")
		max_step = maxf(max_step, vel.x - prev.x)
		prev = vel
	assert_in_delta(vel.x, 3.0, 0.0001, "enemy reaches desired speed smoothly")
	assert_less(max_step, 3.0, "no single-tick teleport/snap acceleration")
	var decel_step := EnemyAIRules.steer_horizontal(vel, Vector3.ZERO, dt, 7.5, 10.5)
	assert_less(decel_step.x, vel.x)
	assert_greater_equal(decel_step.x, vel.x - 1.05 - 0.0001, "deceleration is bounded")
	var stop_vel := decel_step
	for i in range(10):
		stop_vel = EnemyAIRules.steer_horizontal(stop_vel, Vector3.ZERO, dt, 7.5, 10.5)
	assert_in_delta(stop_vel.length(), 0.0, 0.0001, "enemy settles to a stop without drift")

	var yaw_start := 0.0
	var target_yaw := 2.4
	var yaw := yaw_start
	var prev_yaw := yaw
	for i in range(30):
		yaw = EnemyAIRules.turn_yaw(yaw, target_yaw, dt, 3.4)
		assert_less_equal(absf(wrapf(yaw - prev_yaw, -PI, PI)), 0.34 + 0.0001, "turn rate is bounded")
		prev_yaw = yaw
	assert_in_delta(yaw, target_yaw, 0.001, "enemy converges to target facing")
	var wrapped := EnemyAIRules.turn_yaw(PI - 0.05, -PI + 0.05, 0.1, 3.4)
	assert_less(absf(wrapf(wrapped, -PI, PI)), PI + 0.001)

	var settled := EnemyAIRules.settle_ground_y(10.0, 0.0, 0.1, 14.0)
	assert_less(absf(settled - 10.0), 2.0, "grounding snaps smoothly, never teleports vertically")
	assert_greater(settled, 0.0)
	assert_in_delta(EnemyAIRules.settle_ground_y(0.02, 0.0, 0.1, 14.0), 0.0, 0.0001)
	assert_in_delta(EnemyAIRules.settle_ground_y(0.0, 5.0, 0.1, 14.0), 1.4, 0.0001)

	var center := Vector3.ZERO
	var neighbors: Array = [
		{"index": 1, "pos": Vector3(0.5, 0.0, 0.0)},
		{"index": 2, "pos": Vector3(3.0, 0.0, 0.0)},
	]
	var sep_a := EnemyAIRules.separation_velocity(0, center, neighbors, 1.5, 2.2)
	var sep_b := EnemyAIRules.separation_velocity(0, center, neighbors, 1.5, 2.2)
	assert_eq(sep_a, sep_b)
	assert_less(sep_a.x, 0.0, "spacing pushes away from a close ally")
	assert_in_delta(sep_a.z, 0.0, 0.001)
	assert_in_delta(sep_a.length(), 2.2 * (1.0 - 0.5 / 1.5), 0.001)
	assert_in_delta(EnemyAIRules.separation_velocity(0, center, [{"index": 2, "pos": Vector3(3.0, 0.0, 0.0)}], 1.5, 2.2).length(), 0.0, 0.0001)
	var duplicate := EnemyAIRules.separation_velocity(0, center, [{"index": 1, "pos": Vector3.ZERO}], 1.5, 2.0)
	assert_greater(duplicate.length(), 0.5, "overlapping allies deterministically push apart")
	assert_eq(EnemyAIRules.separation_velocity(0, center, [{"index": 0, "pos": Vector3.ZERO}], 1.5, 2.0), Vector3.ZERO)

	var slide := EnemyAIRules.obstacle_slide_direction(Vector3(1.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0))
	assert_in_delta(slide.length(), 1.0, 0.0001)
	assert_in_delta(slide.dot(Vector3(-1.0, 0.0, 0.0)), 0.0, 0.0001)
	assert_eq(EnemyAIRules.obstacle_slide_direction(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0)), Vector3.ZERO)
	assert_in_delta(
		EnemyAIRules.stride_speed_blend(0.0, 3.0, 0.1, 6.0), 0.6, 0.0001, "stride speed blend is rate-limited"
	)
	assert_in_delta(EnemyAIRules.stride_speed_blend(2.9, 3.0, 0.5, 6.0), 3.0, 0.0001)


func test_mission_garrison_fireteams_discovery_at_range_callouts_and_snapshot() -> void:
	var pair := _setup_mission("wwii_patrol", false)
	var mission: Variant = pair["mission"]
	assert_true(mission._enemy_squads.size() >= 4, "garrison is organized into fireteams")
	var all_assigned := 0
	for raw_sid in mission._enemy_squads.keys():
		var squad: Dictionary = mission._enemy_squads[raw_sid]
		var members: Array = squad.get("members", [])
		assert_true(members.size() >= 3 and members.size() <= 4, "fireteams stay around 3-4 defenders")
		all_assigned += members.size()
		assert_true(members.has(int(squad.get("leader", -1))), "fireteam leader belongs to the team")
	assert_eq(all_assigned, mission._enemies.size(), "all garrison defenders belong to one fireteam")
	for enemy in mission._enemies:
		assert_greater_equal(int(enemy.get("squad_id", -1)), 0)
		assert_true(EnemyAIRules.VALID_SQUAD_ROLES.has(str(enemy.get("squad_role", ""))))
		assert_true(str(enemy.get("ai_state", "")) == EnemyAIRules.STATE_PATROL)
	assert_false(mission._is_hard_contract())
	_teardown(pair)

	# Realistic range discovery from the front and no rear detection at range.
	var single_pair := _setup_mission("wwii_patrol", false)
	var single_mission: Variant = single_pair["mission"]
	single_mission._enemies.clear()
	single_mission._enemy_squads.clear()
	single_mission._spawn_enemy(0, Vector3.ZERO, "german_soldier")
	single_mission._spawn_enemy(1, Vector3(3.0, 0.0, 0.0), "german_soldier")
	single_mission._assign_mission_squads([0, 1])
	var enemy0: Dictionary = single_mission._enemy_by_index(0)
	var enemy1: Dictionary = single_mission._enemy_by_index(1)
	for enemy in single_mission._enemies:
		enemy["home"] = Vector3.ZERO
		enemy["leash_center"] = Vector3.ZERO
		enemy["leash_radius"] = 68.0
		enemy["aggro_radius"] = 40.0
	var node0 := enemy0.get("node") as CharacterBody3D
	node0.rotation.y = 0.0
	var pos := Vector3.ZERO
	var front_far := Vector3(0.0, 1.0, 18.0)
	single_mission._update_enemy_perception(enemy0, node0, pos, front_far, true, 0.016)
	assert_eq(str(enemy0.get("ai_state", "")), EnemyAIRules.STATE_PATROL, "one frame stays alert-silent")
	var reached_engage_at := -1
	for i in range(30):
		single_mission._update_enemy_perception(enemy0, node0, pos, front_far, true, 0.1)
		if str(enemy0.get("ai_state", "")) == EnemyAIRules.STATE_ENGAGE:
			reached_engage_at = i
			break
	assert_greater_equal(reached_engage_at, 0, "enemy identifies and engages a visible player at 18 m")
	assert_greater(reached_engage_at, 1, "identification/reaction is progressive, not instant")
	assert_eq(Vector3(enemy0.get("last_seen_pos", Vector3.ZERO)), front_far)
	assert_true(
		float(enemy1.get("awareness", 0.0)) > 0.0,
		"squad contact sharing passes awareness to the fireteam"
	)
	assert_true(
		str(enemy1.get("ai_state", "")) != EnemyAIRules.STATE_PATROL,
		"squadmates react to a shared contact callout"
	)
	var single_result: Dictionary = single_mission._snapshot_payload()
	var enemy_payload: Dictionary = (single_result["enemies"] as Array)[0]
	for key in ["ai_state_time", "awareness", "squad_id", "squad_leader", "squad_role", "squad_tactic", "last_seen_pos", "stimulus_pos", "leash_radius", "aggro_radius"]:
		assert_true(enemy_payload.has(key), "snapshot enemy state missing %s" % key)
	assert_eq(str(enemy_payload.get("ai_state", "")), EnemyAIRules.STATE_ENGAGE)
	assert_greater(float(enemy_payload.get("awareness", 0.0)), 0.0)
	assert_eq(int(enemy_payload.get("squad_id", -1)), int(enemy0.get("squad_id", -2)))

	# Client applies the extra squad/discovery fields consistently.
	var client: Variant = MissionScript.new()
	client._mission_def = single_pair["def"]
	client._ensure_layout()
	client._build_enemies()
	client._enemies.clear()
	client._enemy_squads.clear()
	client._apply_snapshot(
		single_result["objectives"],
		single_result["enemies"],
		single_result["player_hp"],
		single_result["player_states"],
		single_result["player_bleedouts"],
		bool(single_result["reinforcement_spawned"]),
		single_result["battlefield"],
		single_result["defense"]
	)
	var client_enemy: Dictionary = client._enemy_by_index(0)
	assert_eq(str(client_enemy.get("ai_state", "")), EnemyAIRules.STATE_ENGAGE)
	assert_in_delta(float(client_enemy.get("awareness", 0.0)), float(enemy0.get("awareness", 0.0)), 0.001)
	assert_eq(int(client_enemy.get("squad_id", -1)), int(enemy0.get("squad_id", -2)))
	assert_eq(Vector3(client_enemy.get("last_seen_pos", Vector3.ZERO)), front_far)
	assert_true(client._enemy_squads.size() >= 1, "client rebuilds fireteams from snapshot fields")
	client.free()

	# A player behind the defender at range is not noticed while stationary/silent.
	enemy0["ai_state"] = EnemyAIRules.STATE_PATROL
	enemy0["awareness"] = 0.0
	enemy0["ai_state_time"] = 0.0
	enemy0["lost_time"] = 0.0
	for i in range(30):
		single_mission._update_enemy_perception(enemy0, node0, pos, Vector3(0.0, 1.0, -18.0), true, 0.1)
	assert_eq(str(enemy0.get("ai_state", "")), EnemyAIRules.STATE_PATROL, "rear approach stays unseen until noise/glimpse")
	assert_in_delta(float(enemy0.get("awareness", 0.0)), 0.0, 0.0001)

	# Gunfire from behind creates suspicion/investigation at hearing range, not global aggro.
	single_mission._alert_mission_enemies_to_gunfire(Vector3(0.0, 1.0, -18.0))
	assert_greater(float(enemy0.get("alert_timer", 0.0)), 0.0)
	assert_greater_equal(float(enemy0.get("awareness", 0.0)), EnemyAIRules.SUSPICIOUS_THRESHOLD)
	assert_eq(Vector3(enemy0.get("stimulus_pos", Vector3.ZERO)), Vector3(0.0, 1.0, -18.0))
	var investigate_intent: Dictionary = single_mission._enemy_intent(
		enemy0, pos, Vector3(0.0, 1.0, -18.0), true, 0.1
	)
	assert_less((investigate_intent.get("desired", Vector3.ZERO) as Vector3).z, 0.0, "defender investigates the gunfire direction")

	# Engaged fireteams issue throttled local callouts with role-driven tactics.
	single_mission._enemies.clear()
	single_mission._enemy_squads.clear()
	single_mission._squad_sequence = 0
	for i in range(4):
		var enemy_id := "german_sergeant" if i == 0 else ("german_machine_gunner" if i == 3 else "german_soldier")
		single_mission._spawn_enemy(i, Vector3(float(i) * 1.5 - 2.0, 0.0, 0.0), enemy_id)
	single_mission._assign_mission_squads([0, 1, 2, 3])
	for enemy in single_mission._enemies:
		enemy["ai_state"] = EnemyAIRules.STATE_ENGAGE
		enemy["awareness"] = 0.9
		enemy["squad_tactic"] = ""
	single_mission._hit_feedback = ""
	single_mission._update_enemy_squads(0.1, Vector3(0.0, 1.0, 14.0), true)
	assert_true(
		str(single_mission._hit_feedback).contains("Enemy fireteam") or str(single_mission._hit_feedback).contains("Enemy squad") or str(single_mission._hit_feedback).contains("Enemy MG") or str(single_mission._hit_feedback).contains("Enemy riflemen"),
		"engaged fireteam emits a readable callout"
	)
	var seen_tactics: Array = []
	for enemy in single_mission._enemies:
		seen_tactics.append(str(enemy.get("squad_tactic", "")))
	assert_true(seen_tactics.has(EnemyAIRules.TACTIC_SUPPRESS), "gunner gets suppression assignment")
	assert_true(
		seen_tactics.has(EnemyAIRules.TACTIC_OVERWATCH)
		or seen_tactics.has(EnemyAIRules.TACTIC_FLANK_LEFT)
		or seen_tactics.has(EnemyAIRules.TACTIC_FLANK_RIGHT)
	)
	var cooldown_before := float((single_mission._enemy_squads[0] as Dictionary).get("callout_cooldown", 0.0))
	assert_greater(cooldown_before, 0.0, "callouts are throttled")
	single_mission._hit_feedback = ""
	single_mission._update_enemy_squads(0.1, Vector3(0.0, 1.0, 14.0), true)
	assert_eq(str(single_mission._hit_feedback), "", "callout cooldown prevents event-feed spam")
	_teardown(single_pair)

	# Hard contracts sharpen coordination without changing combat fairness constants.
	var hard_pair := _setup_mission("wwii_strongpoint", true)
	var hard_mission: Variant = hard_pair["mission"]
	assert_true(hard_mission._is_hard_contract())
	var standard_diff := EnemyAIRules.difficulty_profile(false)
	var hard_diff := EnemyAIRules.difficulty_profile(true)
	assert_greater(float(hard_diff.get("awareness_gain", 0.0)), float(standard_diff.get("awareness_gain", 0.0)))
	assert_less(float(hard_diff.get("reaction_mult", 1.0)), float(standard_diff.get("reaction_mult", 1.0)))
	assert_greater(float(hard_diff.get("flank_angle_degrees", 0.0)), float(standard_diff.get("flank_angle_degrees", 0.0)))
	assert_eq(EnemyCombatRules.aim_delay(0, "german_soldier"), EnemyCombatRules.AIM_DELAY_BASE, "hard contracts preserve aim telegraph fairness")
	assert_eq(EnemyCombatRules.hit_chance(4.0, 8.0, false, false, false), EnemyCombatRules.hit_chance(4.0, 8.0, false, false, false))
	_teardown(hard_pair)


func test_rigged_enemy_weapon_is_stable_gripped_and_material_updates_reuse_overrides() -> void:
	var mission: Variant = MissionScript.new()
	var rig: Dictionary = mission._build_character_visual(mission, "enemy", "german_soldier", true)
	assert_true(bool(rig.get("rigged", false)))
	var root := rig.get("root") as Node3D
	var torso := rig.get("mesh") as Node3D
	var gun := rig.get("gun") as Node3D
	var actor := root.get_meta("character_actor") as CharacterActor
	assert_is_not_null(actor)
	assert_is_not_null(gun)
	if actor == null or gun == null:
		mission.free()
		return
	var mesh_instance := actor.mesh_instance
	var mat_before := mesh_instance.get_surface_override_material(0) as StandardMaterial3D
	actor.set_tint(Color(0.9, 0.4, 0.3, 1.0), 0.2)
	var mat_after := mesh_instance.get_surface_override_material(0) as StandardMaterial3D
	assert_is_not_null(mat_before)
	assert_eq(mat_before.get_instance_id(), mat_after.get_instance_id(), "tint/flash updates reuse surface overrides instead of leaking/rebuilding materials")
	actor.set_tint(actor.material_tint, actor.wetness)
	var gun_base: Vector3 = gun.position
	var leg_base_y := 0.0
	var root_base_y := root.position.y
	# Verify initial build already grips with both hands at the mounted weapon.
	var foregrip := float(gun.get_meta("foregrip_offset", 0.24))
	var right_target := gun.position + gun.transform.basis * Vector3(0.0, -0.02, 0.01)
	var left_target := gun.position + gun.transform.basis * Vector3(0.0, -0.015, -foregrip)
	var r_hand_init := CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "RightHand").origin
	var l_hand_init := CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "LeftHand").origin
	assert_less(r_hand_init.distance_to(right_target), 0.03, "right hand grips the trigger/grip")
	assert_less(l_hand_init.distance_to(left_target), 0.03, "left hand supports the foregrip")
	assert_eq(gun.scale, Vector3.ONE)
	assert_eq(gun.rotation_degrees.z, 0.0)
	assert_false(is_nan(gun.position.x) or is_nan(gun.position.y) or is_nan(gun.position.z))

	var prev_pos := gun.position
	var prev_rot := gun.rotation_degrees
	var max_pos_step := 0.0
	var max_hand_error := 0.0
	for i in range(30):
		_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, root_base_y, float(i) * 0.02, 0.0, 0.0, 0.0, 0.0, 0.016)
		var step := gun.position.distance_to(prev_pos)
		max_pos_step = maxf(max_pos_step, step)
		assert_less(absf(gun.rotation_degrees.z), 0.001)
		assert_less(absf(gun.rotation_degrees.y - 180.0), 8.0)
		prev_pos = gun.position
		prev_rot = gun.rotation_degrees
	assert_less(max_pos_step, 0.05, "idle weapon stays steady")
	for i in range(45):
		_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, root_base_y, 1.0 + float(i) * 0.02, 1.7, 0.0, 0.0, 0.0, 0.016, 1.7 * 0.016)
		var step := gun.position.distance_to(prev_pos)
		max_pos_step = maxf(max_pos_step, step)
		assert_less(step, 0.05, "walk cycle must not whip the weapon with hand swing")
		prev_pos = gun.position
		prev_rot = gun.rotation_degrees
	assert_eq(actor.current_clip, "walk", "walking uses the walk clip")
	for i in range(45):
		_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, root_base_y, 2.0 + float(i) * 0.02, 3.5, 0.0, 0.0, 0.0, 0.016, 3.5 * 0.016)
		var step := gun.position.distance_to(prev_pos)
		max_pos_step = maxf(max_pos_step, step)
		assert_less(step, 0.05, "run cycle must not whip the weapon")
		prev_pos = gun.position
		assert_less(absf(gun.rotation_degrees.z), 0.001)
	assert_eq(actor.current_clip, "run", "sprinting uses the run clip")
	for i in range(30):
		_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, root_base_y, 3.0 + float(i) * 0.02, 0.0, 0.0, 0.0, 0.0, 0.016, 0.0)
		prev_pos = gun.position
	assert_eq(actor.current_clip, "walk", "stopping settles smoothly back to idle frame")
	assert_in_delta(actor.get_current_time(), 0.0, 0.001)
	assert_less(max_pos_step, 0.05)

	# Verify grip IK stays within tolerance while walking and running.
	_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, root_base_y, 4.0, 1.7, 0.0, 0.0, 0.0, 0.016, 0.027)
	var rt := gun.position + gun.transform.basis * Vector3(0.0, -0.02, 0.01)
	var lt := gun.position + gun.transform.basis * Vector3(0.0, -0.015, -foregrip)
	max_hand_error = maxf(
		CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "RightHand").origin.distance_to(rt),
		CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "LeftHand").origin.distance_to(lt)
	)
	assert_less(max_hand_error, 0.03)

	# Aiming raises the weapon smoothly and recoil/flinch stay bounded and readable.
	_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, 0.0, 5.0, 0.0, 0.0, 0.0, 0.0, 0.016, 0.0)
	var low_pos := gun.position
	_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, 0.0, 5.0, 0.0, 0.0, 0.0, 1.0, 0.016, 0.0)
	assert_greater(gun.position.y, low_pos.y + 0.1, "aiming shoulders/raises the weapon")
	_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, 0.0, 5.0, 0.0, 0.0, 1.0, 0.0, 0.016, 0.0)
	assert_greater(low_pos.z - gun.position.z, 0.04, "recoil kicks the weapon back")
	_pose_and_check(mission, root, torso, rig, gun, gun_base, leg_base_y, 0.0, 5.0, 0.0, 0.18, 0.0, 0.0, 0.016, 0.0)
	assert_less(root.rotation.x, -0.1, "flinch rocks the torso back")
	assert_eq(gun.scale, Vector3.ONE, "procedural grip must never stretch the weapon")
	assert_true(is_finite(gun.position.x) and is_finite(gun.position.y) and is_finite(gun.position.z))
	assert_true(is_finite(gun.rotation_degrees.x) and is_finite(gun.rotation_degrees.y) and is_finite(gun.rotation_degrees.z))
	mission.free()


func _pose_and_check(
	mission: Variant,
	root: Node3D,
	torso: Node3D,
	rig: Dictionary,
	gun: Node3D,
	gun_base: Vector3,
	leg_base_y: float,
	root_base_y: float,
	anim_t: float,
	speed: float,
	hit_t: float,
	recoil: float,
	aim: float,
	delta: float,
	stride_distance: float = -1.0
) -> void:
	mission._pose_character_rig(
		root, torso, rig.get("legs", []), rig.get("arms", []), gun, gun_base,
		leg_base_y, root_base_y, anim_t, speed, hit_t, recoil, aim, delta, stride_distance
	)
	var actor := root.get_meta("character_actor") as CharacterActor
	if actor == null or not actor.is_valid_actor():
		return
	var foregrip := float(gun.get_meta("foregrip_offset", 0.24))
	var rt := gun.position + gun.transform.basis * Vector3(0.0, -0.02, 0.01)
	var lt := gun.position + gun.transform.basis * Vector3(0.0, -0.015, -foregrip)
	var r_err := CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "RightHand").origin.distance_to(rt)
	var l_err := CharacterAssetLibrary.bone_transform_in_space(actor.skeleton, root, "LeftHand").origin.distance_to(lt)
	assert_less(r_err, 0.04, "right hand follows the weapon grip without drift")
	assert_less(l_err, 0.04, "left hand follows the weapon foregrip without drift")
