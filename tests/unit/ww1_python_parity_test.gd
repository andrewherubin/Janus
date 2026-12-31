extends "res://tests/framework/test_case.gd"

## Shared Python/GDScript WW1 pure rules parity tests. Reads the committed
## fixtures under game/tests/parity/ (generated from the Python reference) and
## replays the same operations through the GDScript mirrors.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const ACTIONS_FIXTURE := "res://game/tests/parity/ww1_actions_cases.json"
const MOVEMENT_FIXTURE := "res://game/tests/parity/ww1_movement_cases.json"
const SECTOR_FIXTURE := "res://game/tests/parity/ww1_sector_cases.json"
const BALLISTICS_FIXTURE := "res://game/tests/parity/ww1_ballistics_cases.json"
const SECTOR_DATA := "res://game/data/eras/ww1/sector_ancre_juniper.json"
const MISSIONS_DATA := "res://game/data/eras/ww1/missions_ww1.json"
const TOL := 1e-4


func _load_json(path: String) -> Variant:
	assert_true(FileAccess.file_exists(path), "missing fixture: %s" % path)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary or parsed is Array, "invalid JSON: %s" % path)
	return parsed


func _diff(actual: Variant, expected: Variant, path: String, errors: Array, tol: float = TOL) -> void:
	if expected == null:
		if actual != null:
			errors.append("%s: expected null got %s" % [path, str(actual)])
		return
	var expected_type: int = typeof(expected)
	if expected_type == TYPE_BOOL:
		if typeof(actual) != TYPE_BOOL or bool(actual) != bool(expected):
			errors.append("%s: expected bool %s got %s" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_STRING:
		if typeof(actual) != TYPE_STRING or str(actual) != str(expected):
			errors.append("%s: expected '%s' got '%s'" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_FLOAT or expected_type == TYPE_INT:
		var actual_type: int = typeof(actual)
		if actual_type != TYPE_FLOAT and actual_type != TYPE_INT:
			errors.append("%s: expected number %s got %s" % [path, str(expected), str(actual)])
			return
		if absf(float(actual) - float(expected)) > tol:
			errors.append("%s: expected %s got %s" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_ARRAY:
		if typeof(actual) != TYPE_ARRAY:
			errors.append("%s: expected array got %s" % [path, str(actual)])
			return
		var actual_arr: Array = actual as Array
		var expected_arr: Array = expected as Array
		if actual_arr.size() != expected_arr.size():
			errors.append(
				"%s: array size expected %d got %d" % [path, expected_arr.size(), actual_arr.size()]
			)
			return
		for index in range(expected_arr.size()):
			_diff(actual_arr[index], expected_arr[index], "%s[%d]" % [path, index], errors, tol)
		return
	if expected_type == TYPE_DICTIONARY:
		if typeof(actual) != TYPE_DICTIONARY:
			errors.append("%s: expected dictionary got %s" % [path, str(actual)])
			return
		var actual_dict: Dictionary = actual as Dictionary
		var expected_dict: Dictionary = expected as Dictionary
		for key in expected_dict.keys():
			if not actual_dict.has(key):
				errors.append("%s: missing key %s" % [path, str(key)])
				continue
			_diff(actual_dict[key], expected_dict[key], "%s.%s" % [path, str(key)], errors, tol)
		for key in actual_dict.keys():
			if not expected_dict.has(key):
				errors.append("%s: unexpected key %s" % [path, str(key)])
		return
	errors.append("%s: unsupported expected type %d" % [path, expected_type])


func _assert_trace(actual: Variant, expected: Variant, label: String) -> void:
	var errors: Array = []
	_diff(actual, expected, label, errors)
	if not errors.is_empty():
		var preview: Array = errors.slice(0, 6)
		fail("%s: %s" % [label, " | ".join(preview)])
	else:
		assert_true(true, label)


func _error_string(value: Variant) -> String:
	if typeof(value) == TYPE_DICTIONARY and (value as Dictionary).has("error"):
		return str((value as Dictionary)["error"])
	return ""


func _action_query(state: Variant) -> Dictionary:
	return {
		"time": float(state.time),
		"aiming": bool(state.aiming),
		"crouched": bool(state.crouched),
		"sprinting": bool(state.sprinting),
		"ammo_in_mag": int(state.ammo_in_mag),
		"reserve_ammo": int(state.reserve_ammo),
		"fire_cooldown": float(state.fire_cooldown),
		"grenades_detonated": int(state.grenades_detonated),
		"active_kind": str(state.active_kind()),
		"fuse_active": bool(state.fuse_active()),
		"is_busy": bool(state.is_busy()),
		"fire_block_reason": str(state.fire_block_reason()),
		"can_fire": bool(state.can_fire()),
		"sprint_block_reason": str(state.sprint_block_reason()),
		"can_sprint": bool(state.can_sprint()),
		"aim_block_reason": str(state.aim_block_reason()),
		"can_aim": bool(state.can_aim()),
		"reload_block_reason": str(state.reload_block_reason()),
		"can_reload": bool(state.can_reload()),
		"melee_block_reason": str(state.melee_block_reason()),
		"can_melee": bool(state.can_melee()),
		"grenade_block_reason": str(state.grenade_block_reason()),
		"can_throw_grenade": bool(state.can_throw_grenade()),
	}


func _replay_actions_case(case: Dictionary) -> Array:
	var options: Dictionary = {}
	if case.get("ammo_in_mag") != null:
		options["ammo_in_mag"] = int(case["ammo_in_mag"])
	if case.get("reserve_ammo") != null:
		options["reserve_ammo"] = int(case["reserve_ammo"])
	if bool(case.get("crouched", false)):
		options["crouched"] = true
	var state: Variant = TimelineScript.parity_state_for(str(case["weapon_id"]), options)
	var trace: Array = []
	for op_variant in (case["ops"] as Array):
		var op: Dictionary = op_variant as Dictionary
		var name: String = str(op["op"])
		var result: Variant = null
		match name:
			"request_ads":
				result = state.request_ads(bool(op["enabled"]))
			"request_sprint":
				result = state.request_sprint(bool(op["enabled"]))
			"request_fire":
				result = state.request_fire()
			"request_reload":
				result = state.request_reload(bool(op.get("force", false)))
			"request_melee":
				result = state.request_melee()
			"request_grenade":
				result = state.request_grenade()
			"step":
				result = state.step(float(op["dt"]))
			"query":
				result = _action_query(state)
			"set_crouched":
				state.crouched = bool(op["value"])
				result = bool(state.crouched)
			"snapshot_round_trip":
				var before: Dictionary = state.snapshot()
				var copied: Dictionary = before.duplicate(true)
				var restored: Variant = TimelineScript.parity_state_from_snapshot(copied)
				state = restored
				result = {"before": before, "after": restored.snapshot()}
			_:
				fail("unknown action op %s" % name)
		trace.append({"op": name, "result": result})
	return trace


func _actions_error(kind: String, args: Dictionary) -> String:
	var result: Variant = {}
	match kind:
		"actions_for_unknown":
			result = TimelineScript.parity_actions_for(str(args["weapon_id"]))
		"build_reload_unknown":
			result = TimelineScript.parity_build_reload(str(args["reload_kind"]), args["duration"])
		"build_ads_raise_range":
			result = TimelineScript.parity_build_ads_raise(args["duration"])
		"profile_override_range":
			result = TimelineScript.parity_actions_for(str(args["weapon_id"]), args["overrides"] as Dictionary)
		"build_bolt_cycle_range":
			result = TimelineScript.parity_build_bolt_cycle(args["duration"])
		"build_sprint_enter_range":
			result = TimelineScript.parity_build_sprint_enter(args["duration"])
		"build_melee_unknown":
			result = TimelineScript.parity_build_melee(str(args["melee_kind"]), args["duration"])
		"snapshot_bad_schema":
			result = TimelineScript.parity_state_from_snapshot(args["snapshot"] as Dictionary)
		_:
			fail("unknown action error kind %s" % kind)
	return _error_string(result)


func test_actions_parity_profiles_and_errors() -> void:
	var fixture: Dictionary = _load_json(ACTIONS_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-ww1-actions-parity-v1")
	var profile_cases: Array = fixture["profile_cases"] as Array
	assert_greater_equal(profile_cases.size(), 11)
	for case_variant in profile_cases:
		var case: Dictionary = case_variant as Dictionary
		var weapon_id: String = str(case["weapon_id"])
		var overrides: Dictionary = case.get("overrides", {}) as Dictionary
		var reload_kind: String = str(case.get("reload_kind", ""))
		var profile: Dictionary = TimelineScript.parity_actions_for(weapon_id, overrides, reload_kind)
		_assert_trace(profile, case["expected_profile"], "profile:%s" % weapon_id)
		var specs: Dictionary = TimelineScript.parity_action_specs(profile)
		_assert_trace(specs, case["expected_specs"], "specs:%s" % weapon_id)
	for case_variant in (fixture["error_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var kind: String = str(case["kind"])
		assert_eq(
			_actions_error(kind, case["args"] as Dictionary),
			str(case["expected_error"]),
			"action error %s" % kind
		)


func test_actions_parity_scenarios() -> void:
	var fixture: Dictionary = _load_json(ACTIONS_FIXTURE) as Dictionary
	var scenarios: Array = fixture["scenarios"] as Array
	assert_greater_equal(scenarios.size(), 8)
	for case_variant in scenarios:
		var case: Dictionary = case_variant as Dictionary
		var name: String = str(case["name"])
		var trace: Array = _replay_actions_case(case)
		_assert_trace(trace, case["expected_trace"], "actions:%s" % name)


func _movement_query(state: Variant) -> Dictionary:
	var snap: Dictionary = state.snapshot()
	return {
		"time": float(state.time),
		"x": float(state.x),
		"z": float(state.z),
		"stance": str(state.stance),
		"aiming": bool(state.aiming),
		"sprinting": bool(state.sprinting),
		"stamina": float(state.stamina),
		"sprint_cooldown": float(state.sprint_cooldown),
		"traversal": snap["traversal"],
		"traversal_active": str(state.traversal_active()),
		"current_speed": float(state.current_speed()),
		"sprint_block_reason": str(state.sprint_block_reason()),
		"can_sprint": bool(state.can_sprint()),
	}


func _replay_movement_case(case: Dictionary) -> Array:
	var initial: Dictionary = case.get("initial", {}) as Dictionary
	var state: Variant = WW1MovementRules.state_from_options(initial)
	var trace: Array = []
	for op_variant in (case["ops"] as Array):
		var op: Dictionary = op_variant as Dictionary
		var name: String = str(op["op"])
		var result: Variant = null
		match name:
			"request_crouch":
				result = state.request_crouch(bool(op["enabled"]))
			"request_aim":
				result = state.request_aim(bool(op["enabled"]))
			"request_sprint":
				result = state.request_sprint(bool(op["enabled"]))
			"request_traversal":
				result = state.request_traversal(str(op["kind"]), op.get("params", {}) as Dictionary)
			"request_jump":
				result = state.request_jump()
			"step":
				result = state.step(
					float(op["dt"]),
					float(op.get("move_x", 0.0)),
					float(op.get("move_z", 0.0))
				)
			"query":
				result = _movement_query(state)
			"snapshot_round_trip":
				var before: Dictionary = state.snapshot()
				var copied: Dictionary = before.duplicate(true)
				var restored: Variant = WW1MovementRules.state_from_snapshot(copied)
				state = restored
				result = {"before": before, "after": restored.snapshot()}
			_:
				fail("unknown movement op %s" % name)
		trace.append({"op": name, "result": result})
	return trace


func _movement_error(kind: String, args: Dictionary) -> String:
	var params: Dictionary = args.duplicate(true)
	match kind:
		"plan_traversal", "plan_traversal_unknown_kind", "plan_traversal_height":
			return _error_string(WW1MovementRules.plan_traversal(str(args["kind"]), params))
		"movement_speed_bad_stance":
			return _error_string(WW1MovementRules.movement_speed(str(args["stance"])))
		"effective_handling_time_zero", "effective_handling_time_type":
			return _error_string(WW1MovementRules.effective_handling_time(args["base_seconds"]))
		"classify_negative":
			return _error_string(WW1MovementRules.classify_traversal(args["height_m"]))
		"state_invalid_stance":
			return _error_string(WW1MovementRules.state_from_options(args["options"] as Dictionary))
		"snapshot_bad_schema":
			return _error_string(WW1MovementRules.state_from_snapshot(args["snapshot"] as Dictionary))
		_:
			fail("unknown movement error kind %s" % kind)
	return ""


func test_movement_parity_static_and_scenarios() -> void:
	var fixture: Dictionary = _load_json(MOVEMENT_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-ww1-movement-parity-v1")
	_assert_trace(WW1MovementRules.movement_constants(), fixture["movement_constants"], "movement_constants")
	_assert_trace(WW1MovementRules.capsule_profile(), fixture["capsule_profile"], "capsule_profile")
	assert_in_delta(
		WW1MovementRules.weapon_handling_multiplier(),
		float(fixture["weapon_handling_multiplier"]),
		0.00001
	)
	for case_variant in (fixture["effective_handling_time_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual: Variant = WW1MovementRules.effective_handling_time(float(case["base_seconds"]))
		_assert_trace(actual, case["expected"], "effective_handling_time")
	for case_variant in (fixture["rule_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual: Variant = WW1MovementRules.traversal_rule(str(case["kind"]))
		_assert_trace(actual, case["expected"], "rule:%s" % str(case["kind"]))
	for case_variant in (fixture["classification_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual: Variant = WW1MovementRules.classify_traversal(
			case["height_m"],
			case.get("clearance_m", 1.0),
			case.get("gap_m", 0.0),
			case.get("floor_angle_deg", 0.0),
			bool(case.get("has_ladder", false))
		)
		_assert_trace(actual, case["expected"], "classify")
	for case_variant in (fixture["plan_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual: Variant = WW1MovementRules.plan_traversal(
			str(case["kind"]), case["params"] as Dictionary
		)
		_assert_trace(actual, case["expected"], "plan:%s" % str(case["kind"]))
	for case_variant in (fixture["speed_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual: Variant = WW1MovementRules.movement_speed(
			str(case["stance"]),
			bool(case["aiming"]),
			bool(case["sprinting"]),
			bool(case["traversing"])
		)
		_assert_trace(actual, case["expected"], "speed")
	for case_variant in (fixture.get("fall_damage_cases", []) as Array):
		var case: Dictionary = case_variant as Dictionary
		var actual_fall: Variant = WW1MovementRules.fall_damage(float(case["fall_height_m"]))
		_assert_trace(actual_fall, case["expected"], "fall_damage:%s" % str(case["fall_height_m"]))
	for case_variant in (fixture["error_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var kind: String = str(case["kind"])
		assert_eq(
			_movement_error(kind, case["args"] as Dictionary),
			str(case["expected_error"]),
			"movement error %s" % kind
		)
	for case_variant in (fixture["scenarios"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var name: String = str(case["name"])
		var trace: Array = _replay_movement_case(case)
		_assert_trace(trace, case["expected_trace"], "movement:%s" % name)


func _canonical_sector_snapshot(snapshot: Dictionary) -> Dictionary:
	var out: Dictionary = snapshot.duplicate(true)
	out["rng_state"] = WW1SectorRules.u64_hex(int(out["rng_state"]))
	return out


func _sector_query(state: Variant) -> Dictionary:
	var wire_states: Dictionary = {}
	var active_wires: Array = state.active_wire_ids()
	for wire_id in active_wires:
		wire_states[str(wire_id)] = str(state.wire_status(str(wire_id)))
	var objectives_out: Array = []
	for objective_variant in (state.objectives as Array):
		var objective: Dictionary = objective_variant as Dictionary
		objectives_out.append({
			"kind": str(objective["kind"]),
			"role": str(objective["role"]),
			"side_selector": str(objective["side_selector"]),
			"side": str(objective["side"]),
			"target_id": str(objective["target_id"]),
			"done": bool(state.objective_done(objective)),
		})
	var fuses_out: Dictionary = {}
	var fuse_keys: Array = (state.dugout_fuses as Dictionary).keys()
	fuse_keys.sort()
	for key in fuse_keys:
		fuses_out[str(key)] = float((state.dugout_fuses as Dictionary)[key])
	var picks_out: Array = []
	for picks_variant in (state.wave_picks as Array):
		var row: Array = []
		for lane in (picks_variant as Array):
			row.append(str(lane))
		picks_out.append(row)
	return {
		"time": float(state.time),
		"phase": str(state.phase()),
		"phase_index": int(state.phase_index),
		"phase_started_at": float(state.phase_started_at),
		"phase_elapsed": float(state.phase_elapsed()),
		"outcome": str(state.outcome),
		"outcome_reason": str(state.outcome_reason),
		"is_finished": bool(state.is_finished()),
		"is_victory": bool(state.is_victory()),
		"is_loss": bool(state.is_loss()),
		"barrage_active": bool(state.barrage_active()),
		"barrage_line_m": float(state.barrage_line_m()),
		"barrage_lift_time_seconds": float(state.barrage_lift_time_seconds()),
		"active_action_kind": str(state.active_action_kind()),
		"waves_spawned": int(state.waves_spawned),
		"waves_repelled": int(state.waves_repelled),
		"wave_picks": picks_out,
		"relief_remaining": float(state.relief_remaining()),
		"time_limit_remaining": float(state.time_limit_remaining()),
		"spawn_anchor": state.spawn_anchor(),
		"relief_anchor": state.relief_anchor(),
		"extraction_anchor": state.extraction_anchor(),
		"extraction_ready": bool(state.extraction_ready()),
		"active_wire_ids": active_wires.duplicate(),
		"wire_states": wire_states,
		"node_states": (state.node_states as Dictionary).duplicate(true),
		"dugout_states": (state.dugout_states as Dictionary).duplicate(true),
		"dugout_fuses": fuses_out,
		"objectives": objectives_out,
		"objectives_complete": bool(state.objectives_complete()),
		"snapshot_schema": "janus-ww1-sector-state-v1",
	}


func _load_sector_and_mission(case: Dictionary) -> Dictionary:
	var sector_data: Dictionary = _load_json("res://" + str(case["sector_path"])) as Dictionary
	var mission_data: Dictionary = {}
	if case.has("mission_data"):
		mission_data = case["mission_data"] as Dictionary
	else:
		var missions_doc: Dictionary = _load_json(MISSIONS_DATA) as Dictionary
		var missions: Dictionary = missions_doc["missions"] as Dictionary
		mission_data = missions[str(case["mission_id"])] as Dictionary
	return {
		"sector": WW1SectorRules.sector_from_data(sector_data),
		"mission_value": WW1SectorRules.mission_from_data(mission_data),
		"mission_raw": mission_data,
		"sector_raw": sector_data,
	}


func _replay_sector_case(case: Dictionary) -> Array:
	var loaded: Dictionary = _load_sector_and_mission(case)
	var mission_value: Variant = loaded["mission_value"]
	var mission: Dictionary = mission_value as Dictionary
	var state: Variant = WW1SectorRules.sector_state_create(
		loaded["sector"] as Dictionary,
		mission,
		str(case["player_side"]),
		int(case.get("seed", 0))
	)
	var trace: Array = []
	for op_variant in (case["ops"] as Array):
		var op: Dictionary = op_variant as Dictionary
		var name: String = str(op["op"])
		var result: Variant = null
		match name:
			"step":
				result = state.step(float(op["dt"]))
			"begin_node_action":
				result = state.begin_node_action(str(op["node_id"]))
			"begin_wire_cut":
				if op.has("cut_seconds") and op["cut_seconds"] != null:
					result = state.begin_wire_cut(str(op["wire_id"]), float(op["cut_seconds"]))
				else:
					result = state.begin_wire_cut(str(op["wire_id"]))
			"begin_dugout_charge":
				result = state.begin_dugout_charge(str(op["dugout_id"]))
			"cancel_action":
				result = state.cancel_action()
			"breach_node":
				result = state.breach_node(str(op["node_id"]))
			"fail_mission":
				result = state.fail_mission(str(op["reason"]))
			"complete_extraction":
				result = state.complete_extraction()
			"query":
				result = _sector_query(state)
			"snapshot_round_trip":
				var before: Dictionary = state.snapshot()
				var copied: Dictionary = before.duplicate(true)
				var restored: Variant = WW1SectorRules.sector_state_from_snapshot(
					copied, state.sector as Dictionary, state.mission as Dictionary
				)
				state = restored
				result = {
					"before": _canonical_sector_snapshot(before),
					"after": _canonical_sector_snapshot(restored.snapshot()),
				}
			_:
				fail("unknown sector op %s" % name)
		trace.append({"op": name, "result": result})
	return trace


func _sector_error(kind: String, args: Dictionary) -> String:
	var sector_data: Dictionary = _load_json(SECTOR_DATA) as Dictionary
	var missions_doc: Dictionary = _load_json(MISSIONS_DATA) as Dictionary
	var missions: Dictionary = missions_doc["missions"] as Dictionary
	var assault: Dictionary = (missions["ww1_over_the_top"] as Dictionary).duplicate(true)
	match kind:
		"build_barrage_depth_zero":
			var barrage: Dictionary = {
				"start_ahead_m": 10.0,
				"speed_mps": 1.0,
				"safety_margin_m": 0.0,
				"lift_offset_seconds": 0.0,
				"holds": [],
			}
			return _error_string(WW1SectorRules.build_barrage_schedule(barrage, 0.0))
		"build_barrage_lift_target":
			var barrage2: Dictionary = {
				"start_ahead_m": float(args["start_ahead_m"]),
				"speed_mps": 1.0,
				"safety_margin_m": float(args["safety_margin_m"]),
				"lift_offset_seconds": 0.0,
				"holds": [],
			}
			return _error_string(WW1SectorRules.build_barrage_schedule(barrage2, float(args["depth"])))
		"build_barrage_hold_outside":
			var barrage3: Dictionary = {
				"start_ahead_m": float(args["start_ahead_m"]),
				"speed_mps": 1.0,
				"safety_margin_m": 0.0,
				"lift_offset_seconds": 0.0,
				"holds": [{"at_m": float(args["at_m"]), "hold_seconds": float(args["hold_seconds"])}],
			}
			return _error_string(WW1SectorRules.build_barrage_schedule(barrage3, float(args["depth"])))
		"state_create_bad_side":
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), assault.duplicate(true), str(args["player_side"]), 1
			))
		"state_create_side_not_allowed":
			var restricted: Dictionary = assault.duplicate(true)
			restricted["player_sides"] = ["german_empire"]
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), restricted, str(args["player_side"]), 1
			))
		"state_create_not_selectable":
			var not_selectable: Dictionary = assault.duplicate(true)
			not_selectable["side_selectable"] = false
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), not_selectable, "british_commonwealth", 1
			))
		"state_create_sector_mismatch":
			var mismatch: Dictionary = assault.duplicate(true)
			mismatch["sector_id"] = str(args["sector_id"])
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), mismatch, "british_commonwealth", 1
			))
		"state_create_anchor_mismatch":
			var anchor_mismatch: Dictionary = assault.duplicate(true)
			anchor_mismatch["anchor_side"] = str(args["anchor_side"])
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), anchor_mismatch, "british_commonwealth", 1
			))
		"state_create_empty_plan":
			var empty_plan: Dictionary = assault.duplicate(true)
			empty_plan["phase_plan"] = []
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), empty_plan, "british_commonwealth", 1
			))
		"state_create_missing_barrage":
			var missing_barrage: Dictionary = assault.duplicate(true)
			missing_barrage.erase("barrage")
			return _error_string(WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), missing_barrage, "british_commonwealth", 1
			))
		"snapshot_bad_schema":
			var fresh: Variant = WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), assault.duplicate(true), "british_commonwealth", 1
			)
			return _error_string(WW1SectorRules.sector_state_from_snapshot(
				args["snapshot"] as Dictionary,
				fresh.sector as Dictionary,
				fresh.mission as Dictionary
			))
		"snapshot_sector_mismatch":
			var fresh2: Variant = WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), assault.duplicate(true), "british_commonwealth", 1
			)
			var snap: Dictionary = fresh2.snapshot()
			snap["sector_id"] = str(args["snapshot_sector_id"])
			return _error_string(WW1SectorRules.sector_state_from_snapshot(
				snap, fresh2.sector as Dictionary, fresh2.mission as Dictionary
			))
		"snapshot_mission_mismatch":
			var fresh3: Variant = WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), assault.duplicate(true), "british_commonwealth", 1
			)
			var snap3: Dictionary = fresh3.snapshot()
			snap3["mission_id"] = str(args["snapshot_mission_id"])
			return _error_string(WW1SectorRules.sector_state_from_snapshot(
				snap3, fresh3.sector as Dictionary, fresh3.mission as Dictionary
			))
		"wire_status_unknown":
			var fresh4: Variant = WW1SectorRules.sector_state_from_data(
				sector_data.duplicate(true), assault.duplicate(true), "british_commonwealth", 1
			)
			return _error_string(fresh4.wire_status(str(args["wire_id"])))
		_:
			fail("unknown sector error kind %s" % kind)
	return ""


func test_sector_parity_rng_barrage_and_errors() -> void:
	var fixture: Dictionary = _load_json(SECTOR_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-ww1-sector-parity-v1")
	for case_variant in (fixture["rng_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var rng: Variant = WW1SectorRules.DeterministicRng.new(int(case["seed"]))
		var trace: Array = []
		for op_variant in (case["ops"] as Array):
			var op: Dictionary = op_variant as Dictionary
			var op_name: String = str(op["op"])
			if op_name == "next_u64":
				trace.append({"op": "next_u64", "result": WW1SectorRules.u64_hex(rng.next_u64())})
			elif op_name == "random":
				trace.append({"op": "random", "result": rng.random()})
			else:
				var stop: int = int(op["stop"])
				trace.append({"op": "randrange", "stop": stop, "result": rng.randrange(stop)})
		_assert_trace(trace, case["expected_trace"], "rng:%d" % int(case["seed"]))
	for case_variant in (fixture["barrage_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var name: String = str(case["name"])
		var schedule: Variant = WW1SectorRules.build_barrage_schedule(
			case["barrage"] as Dictionary, float(case["nml_depth_m"])
		)
		_assert_trace(schedule, case["expected_schedule"], "barrage_schedule:%s" % name)
		var line_results: Array = []
		for elapsed in (case["line_queries"] as Array):
			line_results.append(WW1SectorRules.schedule_line_at(schedule, float(elapsed)))
		_assert_trace(line_results, case["expected_line_results"], "barrage_lines:%s" % name)
		var reach_results: Array = []
		for distance in (case["reach_queries"] as Array):
			reach_results.append(
				WW1SectorRules.schedule_time_to_reach(schedule, float(distance))
			)
		_assert_trace(reach_results, case["expected_reach_results"], "barrage_reach:%s" % name)
	for case_variant in (fixture["error_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var kind: String = str(case["kind"])
		assert_eq(
			_sector_error(kind, case["args"] as Dictionary),
			str(case["expected_error"]),
			"sector error %s" % kind
		)


func test_sector_parity_scenarios() -> void:
	var fixture: Dictionary = _load_json(SECTOR_FIXTURE) as Dictionary
	var scenarios: Array = fixture["scenarios"] as Array
	assert_greater_equal(scenarios.size(), 12)
	for case_variant in scenarios:
		var case: Dictionary = case_variant as Dictionary
		var name: String = str(case["name"])
		var trace: Array = _replay_sector_case(case)
		_assert_trace(trace, case["expected_trace"], "sector:%s" % name)


func _v3(raw: Variant) -> Vector3:
	var arr: Array = raw as Array
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


func test_ballistics_parity_profiles_trajectories_and_collisions() -> void:
	var fixture: Dictionary = _load_json(BALLISTICS_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-ww1-ballistics-parity-v1")
	var profiles: Dictionary = fixture["profiles"] as Dictionary
	for wid in profiles.keys():
		var expected: Dictionary = profiles[wid] as Dictionary
		var actual: Dictionary = WW1BallisticsRules.weapon_ballistics(str(wid))
		for key in ["muzzle_velocity_mps", "gravity_mps2", "drag_per_second", "projectile_lifetime_s", "projectile_range_m", "zero_range_m"]:
			assert_in_delta(float(actual[key]), float(expected[key]), 1e-6, "%s.%s" % [wid, key])
	for case_variant in (fixture["drop_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var profile: Dictionary = WW1BallisticsRules.weapon_ballistics(str(case["weapon_id"]))
		var t: Variant = WW1BallisticsRules.time_of_flight(
			float(case["distance_m"]), float(profile["muzzle_velocity_mps"]), float(profile["drag_per_second"])
		)
		var drop: Variant = WW1BallisticsRules.drop_at_distance(
			float(case["distance_m"]), float(profile["muzzle_velocity_mps"]),
			float(profile["gravity_mps2"]), float(profile["drag_per_second"])
		)
		if case["time_of_flight_s"] == null:
			assert_true(t == null, "expected null flight time")
		else:
			assert_in_delta(float(t), float(case["time_of_flight_s"]), 1e-4)
		if case["drop_m"] == null:
			assert_true(drop == null, "expected null drop")
		else:
			assert_in_delta(float(drop), float(case["drop_m"]), 1e-4)
	for case_variant in (fixture["motion_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var res: Dictionary = WW1BallisticsRules.advance_motion(
			_v3(case["position"]), _v3(case["velocity"]), float(case["dt"]),
			float(case["gravity"]), float(case["drag"])
		)
		var exp: Dictionary = case["expected"] as Dictionary
		var ep: Array = exp["position"] as Array
		var ev: Array = exp["velocity"] as Array
		var ap: Vector3 = res["position"] as Vector3
		var av: Vector3 = res["velocity"] as Vector3
		assert_in_delta(ap.x, float(ep[0]), 5e-3)
		assert_in_delta(ap.y, float(ep[1]), 5e-3)
		assert_in_delta(ap.z, float(ep[2]), 5e-3)
		assert_in_delta(av.x, float(ev[0]), 5e-3)
		assert_in_delta(av.y, float(ev[1]), 5e-3)
		assert_in_delta(av.z, float(ev[2]), 5e-3)
	for case_variant in (fixture["substep_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var vel: Vector3 = _v3(case["velocity"])
		assert_eq(
			WW1BallisticsRules.substep_count(vel, float(case["dt"])),
			int(case["expected_count"]),
			"substep count"
		)
		var subs: Array = WW1BallisticsRules.substep_projectile(
			_v3(case["position"]), vel, float(case["dt"]),
			float(case["gravity"]), float(case["drag"])
		)
		var exp_list: Array = case["expected"] as Array
		assert_eq(subs.size(), exp_list.size(), "substep list size")
		for i in range(mini(subs.size(), exp_list.size())):
			var actual: Dictionary = subs[i] as Dictionary
			var expected: Dictionary = exp_list[i] as Dictionary
			var a_end: Vector3 = actual["end"] as Vector3
			var e_end: Array = expected["end"] as Array
			assert_in_delta(a_end.x, float(e_end[0]), 5e-3)
			assert_in_delta(a_end.y, float(e_end[1]), 5e-3)
			assert_in_delta(a_end.z, float(e_end[2]), 5e-3)
			assert_in_delta(float(actual["dt"]), float(expected["dt"]), 1e-5)
			assert_in_delta(float(actual["travel"]), float(expected["travel"]), 5e-3)
	for case_variant in (fixture["trajectory_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var sim: Dictionary = WW1BallisticsRules.simulate_trajectory(
			_v3(case["origin"]), _v3(case["direction"]), str(case["weapon_id"]),
			float(case["step_dt"]),
			null if case["max_time"] == null else float(case["max_time"]),
			null,
			null if case["ground_y"] == null else float(case["ground_y"])
		)
		var exp: Dictionary = case["expected"] as Dictionary
		var ep: Array = exp["end_position"] as Array
		var end_pos: Vector3 = sim["end_position"] as Vector3
		assert_in_delta(end_pos.x, float(ep[0]), 5e-3)
		assert_in_delta(end_pos.y, float(ep[1]), 5e-3)
		assert_in_delta(end_pos.z, float(ep[2]), 5e-3)
		assert_in_delta(float(sim["flight_time"]), float(exp["flight_time"]), 5e-3)
		assert_in_delta(float(sim["distance"]), float(exp["distance"]), 5e-3)
		assert_eq(bool(sim["hit_ground"]), bool(exp["hit_ground"]))
		assert_eq((sim["samples"] as Array).size(), int(exp["sample_count"]))
		var exp_samples: Array = exp["samples"] as Array
		for i in range(mini((sim["samples"] as Array).size(), exp_samples.size())):
			var sp: Vector3 = (sim["samples"] as Array)[i] as Vector3
			var ep3: Array = exp_samples[i] as Array
			assert_in_delta(sp.x, float(ep3[0]), 5e-3)
			assert_in_delta(sp.y, float(ep3[1]), 5e-3)
			assert_in_delta(sp.z, float(ep3[2]), 5e-3)
	for case_variant in (fixture["collision_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var got: float = -1.0
		if str(case["kind"]) == "sphere":
			got = WW1BallisticsRules.segment_sphere_t(
				_v3(case["start"]), _v3(case["end"]), _v3(case["center"]), float(case["radius"])
			)
		else:
			got = WW1BallisticsRules.segment_capsule_t(
				_v3(case["start"]), _v3(case["end"]), _v3(case["a"]), _v3(case["b"]), float(case["radius"])
			)
		assert_in_delta(got, float(case["expected_t"]), 1e-4, "collision %s" % str(case["kind"]))
	for case_variant in (fixture["dispersion_cases"] as Array):
		var case: Dictionary = case_variant as Dictionary
		var dir: Vector3 = WW1BallisticsRules.disperse_direction(
			_v3(case["forward"]), float(case["spread_deg"]), float(case["roll_u"]), float(case["roll_v"])
		)
		var exp_arr: Array = case["expected"] as Array
		assert_in_delta(dir.x, float(exp_arr[0]), 1e-4)
		assert_in_delta(dir.y, float(exp_arr[1]), 1e-4)
		assert_in_delta(dir.z, float(exp_arr[2]), 1e-4)
