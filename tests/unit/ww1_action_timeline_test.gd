extends "res://tests/framework/test_case.gd"

## Pure deterministic WW1 heavy-simulation action timeline tests:
## standards parity, ADS/sprint gates, bolt cycle and casing ordering,
## SMLE detachable-magazine vs Gewehr 98 stripper-clip reloads, interrupts,
## input buffering, sprint-out-to-fire latency, quick actions and determinism.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const FRAME := 1.0 / 60.0


func _load_standards() -> Dictionary:
	var path := "res://docs/design/ww1_standards.json"
	assert_true(FileAccess.file_exists(path), "standards manifest should be readable")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "standards manifest should parse")
	return parsed as Dictionary


func _step_frames(tl: Variant, frames: int, input: Dictionary = {}) -> Dictionary:
	var snap: Dictionary = tl.current_state()
	for i in range(frames):
		snap = tl.step(FRAME, input)
	return snap


func _step_until(tl: Variant, predicate: Callable, max_seconds: float, input: Dictionary = {}) -> float:
	var start: float = float(tl.clock)
	var max_frames: int = int(ceil(max_seconds / FRAME)) + 2
	for i in range(max_frames):
		tl.step(FRAME, input)
		if bool(predicate.call(tl.current_state())):
			return float(tl.clock) - start
	return -1.0


func _events_named(events: Array, name: String) -> Array:
	var out: Array = []
	for item in events:
		if str((item as Dictionary)["event"]) == name:
			out.append(item)
	return out


func _event_names(events: Array) -> Array:
	var out: Array = []
	for item in events:
		out.append(str((item as Dictionary)["event"]))
	return out


func _index_of(events: Array, name: String, start_index: int = 0) -> int:
	for i in range(start_index, events.size()):
		if str((events[i] as Dictionary)["event"]) == name:
			return i
	return -1


func _all_event_times_ordered(events: Array) -> bool:
	for i in range(1, events.size()):
		var prev: float = float((events[i - 1] as Dictionary)["t"])
		var cur: float = float((events[i] as Dictionary)["t"])
		if cur < prev - 1e-6:
			return false
	return true


func test_timeline_specs_parity_with_standards() -> void:
	var standards := _load_standards()
	var anim: Dictionary = standards["animation"]
	var movement: Dictionary = standards["movement"]

	assert_true(float(anim["ads_raise_s"][0]) <= TimelineScript.ADS_RAISE_S)
	assert_true(TimelineScript.ADS_RAISE_S <= float(anim["ads_raise_s"][1]))
	assert_true(float(anim["ads_lower_s"][0]) <= TimelineScript.ADS_LOWER_S)
	assert_true(TimelineScript.ADS_LOWER_S <= float(anim["ads_lower_s"][1]))
	assert_true(float(anim["bolt_cycle_s"][0]) <= TimelineScript.BOLT_CYCLE_S)
	assert_true(TimelineScript.BOLT_CYCLE_S <= float(anim["bolt_cycle_s"][1]))
	assert_true(TimelineScript.SPRINT_OUT_TO_FIRE_S <= float(anim["sprint_out_to_fire_s_max"]))
	assert_true(TimelineScript.SPRINT_ENTER_S <= 0.25)
	assert_true(float(movement["ads_raise_s"][0]) <= TimelineScript.ADS_RAISE_S)
	assert_true(TimelineScript.ADS_RAISE_S <= float(movement["ads_raise_s"][1]))
	assert_eq(anim["sprint_out_to_fire_s_max"], movement["sprint_out_to_fire_s_max"])

	var smle := TimelineScript.timeline_for("smle_no1_mk3")
	var g98 := TimelineScript.timeline_for("gewehr_98")
	for spec in [smle, g98]:
		var s: Dictionary = spec as Dictionary
		assert_eq(s["schema"], "janus-ww1-action-timeline-v1")
		assert_true(s["needs_manual_bolt"])
		assert_in_delta(float(s["ads_raise_s"]), TimelineScript.ADS_RAISE_S, 0.0001)
		assert_in_delta(float(s["ads_lower_s"]), TimelineScript.ADS_LOWER_S, 0.0001)
		assert_in_delta(float(s["bolt_cycle_s"]), TimelineScript.BOLT_CYCLE_S, 0.0001)
		assert_in_delta(float(s["hip_fov_deg"]), 74.0, 0.001)
		assert_in_delta(float(s["ads_fov_deg"]), 48.0, 0.001)
		assert_in_delta(float(s["ads_eye_relief_m"]), 0.20, 0.0001)
		var mv: Dictionary = s["movement"] as Dictionary
		assert_in_delta(float(mv["walk_speed_m_s"]), float(movement["walk_speed_m_s"]), 0.0001)
		assert_in_delta(float(mv["crouch_speed_m_s"]), float(movement["crouch_speed_m_s"]), 0.0001)
		assert_in_delta(float(mv["sprint_speed_m_s"]), float(movement["sprint_speed_m_s"]), 0.0001)
		assert_in_delta(float(mv["weapon_handling_multiplier"]), float(movement["weapon_handling_multiplier"]), 0.0001)
		assert_eq(mv["sprint_while_aiming"], movement["sprint_while_aiming"])
		assert_eq(mv["sprint_while_crouched"], movement["sprint_while_crouched"])
		var bolt_sum := 0.0
		var bolt_phases: Array = s["bolt_phases"] as Array
		var expected_t := 0.0
		for item in bolt_phases:
			var p: Dictionary = item as Dictionary
			assert_in_delta(float(p["t0"]), expected_t, 0.0001)
			expected_t += float(p["duration"])
			assert_in_delta(float(p["t1"]), expected_t, 0.0001)
			bolt_sum += float(p["duration"])
		assert_in_delta(bolt_sum, float(s["bolt_cycle_s"]), 0.0001)
		assert_eq(_event_names(s["bolt_events"] as Array), ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"])
		assert_true(_all_event_times_ordered(s["bolt_events"] as Array), "bolt events sorted")
		var reload_def: Dictionary = s["reload"] as Dictionary
		var reload_sum := 0.0
		var rt := 0.0
		for item in (reload_def["phases"] as Array):
			var rp: Dictionary = item as Dictionary
			assert_in_delta(float(rp["t0"]), rt, 0.0001)
			rt += float(rp["duration"])
			assert_in_delta(float(rp["t1"]), rt, 0.0001)
			reload_sum += float(rp["duration"])
		assert_in_delta(reload_sum, float(reload_def["duration_s"]), 0.0001)
		assert_true(_all_event_times_ordered(reload_def["events"] as Array), "reload events sorted")

	assert_eq(int(smle["magazine_capacity"]), 10)
	assert_eq(smle["reload_type"], "detachable_magazine")
	assert_true(float(anim["reload_s"]["detachable_magazine"][0]) <= float((smle["reload"] as Dictionary)["duration_s"]))
	assert_true(float((smle["reload"] as Dictionary)["duration_s"]) <= float(anim["reload_s"]["detachable_magazine"][1]))
	assert_eq(int(g98["magazine_capacity"]), 5)
	assert_eq(g98["reload_type"], "stripper_clip")
	assert_true(float(anim["reload_s"]["bolt_stripper_clip"][0]) <= float((g98["reload"] as Dictionary)["duration_s"]))
	assert_true(float((g98["reload"] as Dictionary)["duration_s"]) <= float(anim["reload_s"]["bolt_stripper_clip"][1]))
	assert_true(int(TimelineScript.timeline_for("gewehr_98")["magazine_capacity"]) == 5)


func test_ads_raise_lower_and_sprint_gating() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	assert_eq(tl.current_state()["state"], "hip")
	assert_in_delta(float(tl.current_state()["fov_deg"]), 74.0, 0.001)
	assert_true(tl.request_ads(true)["accepted"])
	assert_eq(tl.current_state()["state"], "ads_raise")
	var raise_time := _step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "ads", 1.0)
	assert_greater(raise_time, 0.0)
	assert_in_delta(raise_time, TimelineScript.ADS_RAISE_S, FRAME + 0.001)
	assert_in_delta(float(tl.current_state()["aim_blend"]), 1.0, 0.0001)
	assert_in_delta(float(tl.current_state()["fov_deg"]), 48.0, 0.001)
	var events: Array = tl.events()
	var ads_ready: Array = _events_named(events, "ads_ready")
	assert_eq(ads_ready.size(), 1)
	assert_in_delta(float((ads_ready[0] as Dictionary)["t"]), TimelineScript.ADS_RAISE_S, 0.002)

	var denied: Dictionary = tl.request_sprint(true)
	assert_false(denied["accepted"])
	assert_eq(denied["reason"], "aiming")
	assert_eq(tl.current_state()["state"], "ads", "sprint while aiming must not leave ADS")
	assert_eq((_events_named(tl.events(), "sprint_denied")).size(), 1)

	assert_true(tl.request_ads(false)["accepted"])
	assert_eq(tl.current_state()["state"], "ads_lower")
	var lower_time := _step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "hip", 1.0)
	assert_in_delta(lower_time, TimelineScript.ADS_LOWER_S, FRAME + 0.001)
	assert_in_delta(float(tl.current_state()["aim_blend"]), 0.0, 0.0001)
	assert_in_delta(float(tl.current_state()["fov_deg"]), 74.0, 0.001)

	tl.set_crouched(true)
	var crouch_denied: Dictionary = tl.request_sprint(true)
	assert_false(crouch_denied["accepted"])
	assert_eq(crouch_denied["reason"], "crouched")
	tl.set_crouched(false)
	assert_true(tl.request_sprint(true)["accepted"])
	assert_eq(tl.current_state()["state"], "sprint_enter")
	var enter_time := _step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "sprint", 1.0)
	assert_in_delta(enter_time, TimelineScript.SPRINT_ENTER_S, FRAME + 0.001)
	assert_in_delta(float(tl.current_state()["sprint_blend"]), 1.0, 0.0001)
	assert_in_delta(float(tl.current_state()["fov_deg"]), 78.0, 0.001)

	var ads_in_sprint: Dictionary = tl.request_ads(true)
	assert_true(ads_in_sprint["accepted"])
	assert_eq(ads_in_sprint["reason"], "queued_after_sprint")
	assert_eq(tl.current_state()["state"], "sprint_out")
	assert_true(_step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "ads_raise", 1.0) >= 0.0)
	assert_true(_step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "ads", 1.0) >= 0.0)

	var input_tl := TimelineScript.new("gewehr_98")
	input_tl.step(FRAME, {"ads": true})
	assert_eq(input_tl.current_state()["state"], "ads_raise")
	input_tl.step(FRAME, {"sprint": true})
	assert_eq(input_tl.current_state()["state"], "ads_raise", "held sprint while aiming must be denied")
	input_tl.step(FRAME, {"ads": false, "sprint": false})
	_step_frames(input_tl, 30)
	assert_eq(input_tl.current_state()["state"], "hip")
	input_tl.step(FRAME, {"sprint": true})
	assert_eq(input_tl.current_state()["state"], "sprint_enter")
	_step_frames(input_tl, 20)
	assert_eq(input_tl.current_state()["state"], "sprint")


func test_fire_gating_bolt_cycle_and_casing_order() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	var fired: Dictionary = tl.request_fire()
	assert_true(fired["accepted"])
	assert_eq(tl.current_state()["state"], "fire")
	var during_fire: Dictionary = tl.request_fire()
	assert_false(during_fire["accepted"])
	assert_eq(during_fire["reason"], "busy")
	var shot_time := _step_until(tl, func(s: Dictionary) -> bool: return int(s["rounds"]) == 9, 0.5)
	assert_in_delta(shot_time, TimelineScript.SHOT_FIRED_OFFSET_S, FRAME + 0.001)
	_step_frames(tl, 8)
	assert_eq(tl.current_state()["state"], "hip")
	assert_false(tl.current_state()["bolt_ready"])
	assert_false(tl.current_state()["can_fire"])
	assert_eq(int(tl.current_state()["rounds"]), 9)
	var needs_bolt: Dictionary = tl.request_fire()
	assert_false(needs_bolt["accepted"])
	assert_eq(needs_bolt["reason"], "needs_bolt_cycle")
	var denied_events: Array = _events_named(tl.events(), "fire_denied")
	assert_eq((denied_events[denied_events.size() - 1] as Dictionary)["data"]["reason"], "needs_bolt_cycle")

	var bolt_events_start := tl.events().size()
	var cycle_accepted: Dictionary = tl.request_bolt_cycle()
	assert_true(cycle_accepted["accepted"])
	var max_lift := 0.0
	var max_travel := 0.0
	var cycle_time := 0.0
	var saw_lock_zero_travel := false
	for i in range(80):
		var snap: Dictionary = tl.step(FRAME)
		cycle_time += FRAME
		max_lift = maxf(max_lift, float(snap["bolt_lift_deg"]))
		max_travel = maxf(max_travel, float(snap["bolt_travel_m"]))
		if str(snap["bolt_phase"]) == "lock" and float(snap["bolt_travel_m"]) < 0.0001:
			saw_lock_zero_travel = true
		if snap["state"] == "hip" and bool(snap["bolt_ready"]):
			break
	assert_in_delta(cycle_time, TimelineScript.BOLT_CYCLE_S, 2.0 * FRAME + 0.001)
	assert_in_delta(max_lift, TimelineScript.BOLT_LIFT_DEG, 0.01)
	assert_in_delta(max_travel, TimelineScript.BOLT_TRAVEL_M, 0.0005)
	assert_true(saw_lock_zero_travel, "bolt travel should return before lock")
	assert_true(tl.current_state()["bolt_ready"])
	assert_true(tl.current_state()["can_fire"])
	assert_in_delta(float(tl.current_state()["bolt_lift_deg"]), 0.0, 0.0001)
	assert_in_delta(float(tl.current_state()["bolt_travel_m"]), 0.0, 0.0001)

	var cycle_events: Array = tl.events().slice(bolt_events_start)
	assert_eq(_event_names(cycle_events), ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"])
	assert_true(_all_event_times_ordered(cycle_events))
	var start_t: float = float((cycle_events[0] as Dictionary)["t"])
	assert_in_delta(float((cycle_events[0] as Dictionary)["t"]) - start_t, 0.0, 0.0001)
	assert_in_delta(float((cycle_events[1] as Dictionary)["t"]) - start_t, TimelineScript.BOLT_UNLOCK_S, 2.0 * FRAME)
	assert_in_delta(float((cycle_events[2] as Dictionary)["t"]) - start_t, TimelineScript.BOLT_UNLOCK_S + TimelineScript.BOLT_BACK_S, 2.0 * FRAME)
	assert_in_delta(float((cycle_events[3] as Dictionary)["t"]) - start_t, TimelineScript.BOLT_UNLOCK_S + TimelineScript.BOLT_BACK_S, 0.0001, "casing ejects at bolt_back")
	assert_in_delta(float((cycle_events[4] as Dictionary)["t"]) - start_t, TimelineScript.BOLT_UNLOCK_S + TimelineScript.BOLT_BACK_S + TimelineScript.BOLT_FORWARD_S, 2.0 * FRAME)
	assert_in_delta(float((cycle_events[5] as Dictionary)["t"]) - start_t, TimelineScript.BOLT_CYCLE_S, 2.0 * FRAME)
	assert_eq((cycle_events[3] as Dictionary)["fx"], "casing_eject")
	assert_eq((cycle_events[1] as Dictionary)["audio"], "bolt_unlock")
	assert_true(tl.request_bolt_cycle()["accepted"] == false)
	var second_fire: Dictionary = tl.request_fire()
	assert_true(second_fire["accepted"])
	_step_frames(tl, 8)
	assert_eq(int(tl.current_state()["rounds"]), 8)
	var events: Array = tl.events()
	var lock_index: int = _index_of(events, "bolt_lock")
	var next_trigger: int = _index_of(events, "trigger_pull", lock_index)
	var next_shot: int = _index_of(events, "shot_fired", lock_index)
	assert_true(lock_index >= 0 and next_trigger > lock_index and next_shot > next_trigger, "next shot after bolt_lock")


func test_smle_detachable_reload_events_and_mag_motion() -> void:
	var tl := TimelineScript.new("smle_no1_mk3", 1)
	assert_eq(tl.request_reload()["accepted"], true)
	var reload_start_t: float = float(tl.clock)
	var max_drop := 0.0
	var max_travel := 0.0
	var max_lift := 0.0
	var total := 0.0
	for i in range(220):
		var snap: Dictionary = tl.step(FRAME)
		total += FRAME
		max_drop = maxf(max_drop, float(snap["mag_drop_m"]))
		max_travel = maxf(max_travel, float(snap["bolt_travel_m"]))
		max_lift = maxf(max_lift, float(snap["bolt_lift_deg"]))
		if snap["state"] == "hip" and int(snap["rounds"]) == 10:
			break
	assert_in_delta(total, TimelineScript.RELOAD_SMLE_S, 2.0 * FRAME + 0.002)
	assert_in_delta(max_drop, TimelineScript.SMLE_MAG_DROP_M, 0.0005)
	assert_in_delta(max_travel, TimelineScript.BOLT_TRAVEL_M, 0.0005)
	assert_in_delta(max_lift, TimelineScript.BOLT_LIFT_DEG, 0.01)
	var snap_end: Dictionary = tl.current_state()
	assert_eq(snap_end["state"], "hip")
	assert_in_delta(float(snap_end["mag_drop_m"]), 0.0, 0.0001)
	assert_in_delta(float(snap_end["bolt_travel_m"]), 0.0, 0.0001)
	assert_in_delta(float(snap_end["bolt_lift_deg"]), 0.0, 0.0001)
	assert_true(snap_end["bolt_ready"])
	assert_true(snap_end["can_fire"])
	assert_eq(int(snap_end["rounds"]), 10)
	assert_in_delta(float(snap_end["fov_deg"]), 74.0, 0.001)

	var events: Array = tl.events()
	var names: Array = _event_names(events)
	var expected := [
		"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "mag_release", "mag_drop",
		"mag_fetch", "mag_insert", "mag_seated", "bolt_forward", "bolt_lock", "reload_ready",
	]
	assert_eq(names, expected)
	assert_true(_all_event_times_ordered(events))
	var spec := TimelineScript.timeline_for("smle_no1_mk3")
	var spec_events: Array = (spec["reload"] as Dictionary)["events"] as Array
	for i in range(expected.size()):
		assert_in_delta(float((events[i] as Dictionary)["t"]) - reload_start_t, float((spec_events[i] as Dictionary)["t"]), 2.0 * FRAME + 0.002)
	assert_in_delta(float((events[events.size() - 1] as Dictionary)["t"]) - reload_start_t, TimelineScript.RELOAD_SMLE_S, 2.0 * FRAME + 0.002)
	var full_reject: Dictionary = tl.request_reload()
	assert_false(full_reject["accepted"])
	assert_eq(full_reject["reason"], "mag_full")


func test_g98_stripper_clip_reload_events_and_clip_motion() -> void:
	var tl := TimelineScript.new("gewehr_98", 0)
	assert_true(tl.request_reload()["accepted"])
	var start_t: float = float(tl.clock)
	var saw_clip := false
	var saw_eject_stage := false
	var clip_visible_in_ready_phase := false
	var max_pushed := 0
	var max_travel := 0.0
	var total := 0.0
	for i in range(230):
		var snap: Dictionary = tl.step(FRAME)
		total += FRAME
		if bool(snap["clip_visible"]):
			saw_clip = true
		if str(snap["clip_stage"]) == "clip_eject":
			saw_eject_stage = true
		if str(snap["reload_phase"]) == "ready" and bool(snap["clip_visible"]):
			clip_visible_in_ready_phase = true
		max_pushed = maxi(max_pushed, int(snap["clip_rounds_pushed"]))
		max_travel = maxf(max_travel, float(snap["bolt_travel_m"]))
		if snap["state"] == "hip" and int(snap["rounds"]) == 5:
			break
	assert_in_delta(total, TimelineScript.RELOAD_G98_S, 2.0 * FRAME + 0.002)
	assert_true(saw_clip, "clip prop should be visible during clip phases")
	assert_true(saw_eject_stage, "clip should reach the eject stage")
	assert_false(clip_visible_in_ready_phase, "clip must be hidden before ready phase")
	assert_eq(max_pushed, 5)
	assert_in_delta(max_travel, TimelineScript.BOLT_TRAVEL_M, 0.0005)
	var snap_end: Dictionary = tl.current_state()
	assert_eq(snap_end["state"], "hip")
	assert_false(snap_end["clip_visible"])
	assert_eq(int(snap_end["clip_rounds_pushed"]), 0)
	assert_eq(int(snap_end["rounds"]), 5)
	assert_true(snap_end["bolt_ready"])
	assert_in_delta(float(snap_end["bolt_travel_m"]), 0.0, 0.0001)
	assert_in_delta(float(snap_end["bolt_lift_deg"]), 0.0, 0.0001)

	var events: Array = tl.events()
	var names: Array = _event_names(events)
	var expected := [
		"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "clip_guide", "clip_insert",
		"round_push", "round_push", "round_push", "round_push", "round_push",
		"clip_eject", "bolt_forward", "bolt_lock", "reload_ready",
	]
	assert_eq(names, expected)
	assert_true(_all_event_times_ordered(events))
	assert_eq(int((_events_named(events, "round_push")[0] as Dictionary)["data"]["round_index"]), 1)
	assert_eq(int((_events_named(events, "round_push")[4] as Dictionary)["data"]["round_index"]), 5)
	assert_in_delta(float((events[events.size() - 1] as Dictionary)["t"]) - start_t, TimelineScript.RELOAD_G98_S, 2.0 * FRAME + 0.002)
	var spec := TimelineScript.timeline_for("gewehr_98")
	var spec_events: Array = (spec["reload"] as Dictionary)["events"] as Array
	for i in range(expected.size()):
		assert_in_delta(float((events[i] as Dictionary)["t"]) - start_t, float((spec_events[i] as Dictionary)["t"]), 2.0 * FRAME + 0.002)


func test_reload_interrupt_window_and_commit_rules() -> void:
	var tl := TimelineScript.new("smle_no1_mk3", 3)
	assert_true(tl.request_reload()["accepted"])
	_step_frames(tl, 6)
	var snap: Dictionary = tl.current_state()
	assert_true(snap["reload_interruptible"])
	assert_eq(snap["reload_phase"], "bolt_open")
	var cancelled: Dictionary = tl.request_cancel()
	assert_true(cancelled["accepted"])
	assert_eq(tl.current_state()["state"], "hip")
	assert_eq(int(tl.current_state()["rounds"]), 3, "cancelled reload must not add rounds")
	assert_true(tl.current_state()["bolt_ready"], "cancelled reload restores pre-reload bolt readiness")
	assert_in_delta(float(tl.current_state()["bolt_lift_deg"]), 0.0, 0.0001)
	var cancel_events: Array = _events_named(tl.events(), "reload_cancelled")
	assert_eq(cancel_events.size(), 1)
	assert_eq((cancel_events[0] as Dictionary)["data"]["source"], "cancel")
	assert_eq((cancel_events[0] as Dictionary)["data"]["phase"], "bolt_open")

	assert_true(tl.request_reload()["accepted"])
	_step_frames(tl, 17)
	assert_false(tl.current_state()["reload_interruptible"])
	var late_cancel: Dictionary = tl.request_cancel()
	assert_false(late_cancel["accepted"])
	assert_eq(late_cancel["reason"], "reload_committed")
	var late_sprint: Dictionary = tl.request_sprint(true)
	assert_false(late_sprint["accepted"])
	assert_eq(late_sprint["reason"], "reload_committed")
	assert_eq(tl.current_state()["state"], "reload")
	_step_frames(tl, 170)
	assert_eq(tl.current_state()["state"], "hip")
	assert_eq(int(tl.current_state()["rounds"]), 10)

	var g98 := TimelineScript.new("gewehr_98", 0)
	assert_true(g98.request_reload()["accepted"])
	_step_frames(g98, 6)
	var sprint_interrupt: Dictionary = g98.request_sprint(true)
	assert_true(sprint_interrupt["accepted"])
	assert_eq(sprint_interrupt["reason"], "reload_interrupted")
	assert_eq(g98.current_state()["state"], "sprint_enter")
	assert_true(g98.current_state()["bolt_ready"], "interrupted reload restores bolt readiness")
	var sprint_events: Array = _events_named(g98.events(), "reload_cancelled")
	assert_eq(sprint_events.size(), 1)
	assert_eq((sprint_events[0] as Dictionary)["data"]["source"], "sprint")
	assert_eq(int(g98.current_state()["rounds"]), 0)
	var s := _step_until(g98, func(x: Dictionary) -> bool: return x["state"] == "sprint", 0.5)
	assert_in_delta(s, TimelineScript.SPRINT_ENTER_S, 2.0 * FRAME)


func test_input_buffer_window_success_and_expiry() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	assert_true(tl.request_ads(true)["accepted"])
	_step_frames(tl, 6)
	var early: Dictionary = tl.request_fire()
	assert_true(early["accepted"])
	assert_eq(early["reason"], "buffered")
	assert_true(tl.current_state()["buffered_fire"])
	# Remaining ADS raise is 0.26 s, longer than the 0.18 s buffer window.
	_step_frames(tl, 40)
	assert_eq(tl.current_state()["state"], "ads")
	assert_false(tl.current_state()["buffered_fire"])
	assert_eq((_events_named(tl.events(), "buffer_expired")).size(), 1)
	assert_eq(int(tl.current_state()["rounds"]), 10, "expired buffer must not fire")
	assert_eq((_events_named(tl.events(), "shot_fired")).size(), 0)

	var tl2 := TimelineScript.new("gewehr_98")
	assert_true(tl2.request_ads(true)["accepted"])
	_step_frames(tl2, 15)
	# Remaining raise 0.11 s fits in the 0.18 s buffer window.
	var late: Dictionary = tl2.request_fire()
	assert_true(late["accepted"])
	assert_true(late["buffered"])
	_step_frames(tl2, 25)
	assert_eq(int(tl2.current_state()["rounds"]), 4)
	var ev2: Array = tl2.events()
	assert_eq(_events_named(ev2, "buffer_expired").size(), 0)
	assert_true(_index_of(ev2, "ads_ready") < _index_of(ev2, "trigger_pull"))
	assert_true(_index_of(ev2, "trigger_pull") < _index_of(ev2, "shot_fired"))
	var shot2: Dictionary = _events_named(ev2, "shot_fired")[0]
	assert_true(bool((shot2 as Dictionary)["data"]["buffered"]))

	var tl3 := TimelineScript.new("smle_no1_mk3", 4)
	assert_true(tl3.request_reload()["accepted"])
	_step_frames(tl3, 147)
	# 2.45 s reload: 147 frames leaves about 0.10 s, inside the buffer window.
	var tail_press: Dictionary = tl3.request_fire()
	assert_true(tail_press["accepted"])
	assert_true(tail_press["buffered"])
	_step_frames(tl3, 10)
	var ev3: Array = tl3.events()
	assert_true(_index_of(ev3, "reload_ready") >= 0)
	assert_true(_index_of(ev3, "reload_ready") < _index_of(ev3, "trigger_pull"))
	assert_true(_index_of(ev3, "trigger_pull") < _index_of(ev3, "shot_fired"))
	var shot3: Dictionary = _events_named(ev3, "shot_fired")[0]
	assert_in_delta(float((shot3 as Dictionary)["t"]) - float((ev3[_index_of(ev3, "reload_ready")] as Dictionary)["t"]), TimelineScript.SHOT_FIRED_OFFSET_S, 2.0 * FRAME + 0.002)
	assert_eq(int(tl3.current_state()["rounds"]), 9)


func test_bolt_cycle_buffer_and_early_press_expiry() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	assert_true(tl.request_fire()["accepted"])
	_step_frames(tl, 8)
	assert_false(tl.current_state()["bolt_ready"])
	assert_true(tl.request_bolt_cycle()["accepted"])
	# Early press: 0.72 s cycle remaining is far beyond the 0.18 s buffer window.
	var early: Dictionary = tl.request_fire()
	assert_true(early["accepted"])
	assert_true(early["buffered"])
	_step_frames(tl, 18)
	assert_eq((_events_named(tl.events(), "buffer_expired")).size(), 1)
	_step_frames(tl, 30)
	assert_true(tl.current_state()["bolt_ready"])
	assert_eq(int(tl.current_state()["rounds"]), 9, "expired buffer must not fire after bolt lock")

	var tl2 := TimelineScript.new("gewehr_98")
	assert_true(tl2.request_fire()["accepted"])
	_step_frames(tl2, 8)
	assert_true(tl2.request_bolt_cycle()["accepted"])
	_step_frames(tl2, 35)
	# 0.72 s cycle: ~37 frames in, leaving < 0.18 s.
	var press: Dictionary = tl2.request_fire()
	assert_true(press["accepted"])
	assert_true(press["buffered"])
	_step_frames(tl2, 12)
	var ev: Array = tl2.events()
	var lock_i: int = _index_of(ev, "bolt_lock")
	var trig_i: int = _index_of(ev, "trigger_pull", lock_i)
	assert_true(lock_i >= 0 and trig_i >= 0)
	assert_true(lock_i < trig_i, "buffered fire starts after bolt_lock")
	assert_eq(int(tl2.current_state()["rounds"]), 3)
	var shots: Array = _events_named(ev, "shot_fired")
	var shot: Dictionary = shots[shots.size() - 1]
	assert_true(bool((shot as Dictionary)["data"]["buffered"]))


func test_sprint_out_to_fire_latency_and_event_order() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	assert_true(tl.request_sprint(true)["accepted"])
	_step_frames(tl, 30)
	assert_eq(tl.current_state()["state"], "sprint")
	var press_t: float = float(tl.clock)
	var fire_request: Dictionary = tl.request_fire()
	assert_true(fire_request["accepted"])
	assert_eq(fire_request["reason"], "buffered_sprint_out")
	assert_eq(tl.current_state()["state"], "sprint_out")
	var shot_elapsed := _step_until(tl, func(s: Dictionary) -> bool: return int(s["rounds"]) == 9, 1.0)
	assert_greater(shot_elapsed, 0.0)
	assert_less_equal(shot_elapsed, 0.45, "sprint-out-to-fire must be <= 0.45 s")
	assert_in_delta(shot_elapsed, TimelineScript.SPRINT_OUT_TO_FIRE_S, 2.0 * FRAME + 0.002)
	var shot_event: Dictionary = _events_named(tl.events(), "shot_fired")[0]
	assert_in_delta(float(shot_event["t"]) - press_t, TimelineScript.SPRINT_OUT_TO_FIRE_S, 0.002)
	assert_in_delta(shot_elapsed, TimelineScript.SPRINT_OUT_TO_FIRE_S, 2.0 * FRAME + 0.002)
	var names: Array = _event_names(tl.events())
	assert_true(_index_of(tl.events(), "sprint_exit_start") < _index_of(tl.events(), "sprint_out_ready"))
	assert_true(_index_of(tl.events(), "sprint_out_ready") < _index_of(tl.events(), "trigger_pull"))
	assert_true(_index_of(tl.events(), "trigger_pull") < _index_of(tl.events(), "shot_fired"))
	assert_true(names.has("sprint_out_ready"))
	assert_false(tl.current_state()["bolt_ready"])
	_step_frames(tl, 10)
	assert_eq(tl.current_state()["state"], "hip")
	assert_eq(int(tl.current_state()["rounds"]), 9)

	var tl2 := TimelineScript.new("gewehr_98")
	tl2.step(FRAME, {"sprint": true})
	_step_frames(tl2, 18)
	assert_eq(tl2.current_state()["state"], "sprint")
	var draw: Dictionary = tl2.step(FRAME, {"sprint": false, "fire": true})
	assert_eq(draw["state"], "sprint_out")
	assert_true(draw["pending_fire"])
	var shot_elapsed2 := _step_until(tl2, func(s: Dictionary) -> bool: return int(s["rounds"]) == 4, 1.0)
	assert_less_equal(shot_elapsed2 + FRAME, 0.45)
	assert_in_delta(shot_elapsed2 + FRAME, TimelineScript.SPRINT_OUT_TO_FIRE_S, 3.0 * FRAME + 0.002)


func test_bayonet_grenade_and_quick_action_timings() -> void:
	var tl := TimelineScript.new("smle_no1_mk3")
	var start_t: float = float(tl.clock)
	assert_true(tl.request_bayonet()["accepted"])
	assert_eq(tl.current_state()["state"], "bayonet")
	var snap_early: Dictionary = _step_frames(tl, 4)
	assert_false(snap_early["bayonet_hit_window"])
	_step_until(tl, func(s: Dictionary) -> bool: return bool(s["bayonet_hit_window"]), 1.0)
	assert_true(tl.current_state()["bayonet_hit_window"])
	assert_false(tl.request_fire()["accepted"])
	_step_frames(tl, 7)
	assert_false(tl.current_state()["bayonet_hit_window"])
	_step_until(tl, func(s: Dictionary) -> bool: return s["state"] == "hip", 1.0)
	assert_in_delta(float(tl.clock) - start_t, TimelineScript.BAYONET_THRUST_S, 2.0 * FRAME + 0.002)
	var events: Array = tl.events()
	var bay_events: Array = []
	for item in events:
		if str((item as Dictionary)["event"]).begins_with("bayonet_"):
			bay_events.append(item)
	assert_true(_all_event_times_ordered(bay_events))
	assert_eq(_event_names(bay_events), ["bayonet_start", "bayonet_hit_open", "bayonet_hit_close", "bayonet_end"])
	assert_in_delta(float((bay_events[1] as Dictionary)["t"]) - start_t, TimelineScript.BAYONET_HIT_OPEN_S, 2.0 * FRAME)
	assert_in_delta(float((bay_events[2] as Dictionary)["t"]) - start_t, TimelineScript.BAYONET_HIT_CLOSE_S, 2.0 * FRAME)
	assert_in_delta(float((bay_events[3] as Dictionary)["t"]) - start_t, TimelineScript.BAYONET_THRUST_S, 2.0 * FRAME)

	var tl2 := TimelineScript.new("gewehr_98")
	var g_start: float = float(tl2.clock)
	assert_true(tl2.request_grenade()["accepted"])
	_step_until(tl2, func(s: Dictionary) -> bool: return s["state"] == "hip", 1.5)
	assert_in_delta(float(tl2.clock) - g_start, TimelineScript.GRENADE_THROW_S, 2.0 * FRAME + 0.002)
	var g_events: Array = tl2.events()
	assert_eq(_event_names(g_events), ["grenade_start", "grenade_pin_pull", "grenade_release", "grenade_end"])
	assert_in_delta(float((g_events[2] as Dictionary)["t"]) - g_start, TimelineScript.GRENADE_RELEASE_S, 2.0 * FRAME)
	assert_true(_all_event_times_ordered(g_events))


func test_determinism_and_api_contract() -> void:
	var input_script: Array = [
		{"seconds": 0.25, "input": {}},
		{"press": "ads"},
		{"seconds": 0.45, "input": {}},
		{"press": "fire"},
		{"seconds": 0.15, "input": {}},
		{"press": "bolt_cycle"},
		{"seconds": 0.80, "input": {}},
		{"press": "cancel"},
		{"press": "ads_release"},
		{"seconds": 0.35, "input": {}},
		{"press": "reload"},
		{"seconds": 2.60, "input": {}},
		{"press": "sprint", "input": {}},
		{"seconds": 0.30, "input": {}},
		{"press": "fire"},
		{"seconds": 0.60, "input": {}},
		{"press": "bolt_cycle"},
		{"seconds": 0.80, "input": {}},
	]
	var a := TimelineScript.new("smle_no1_mk3")
	var b := TimelineScript.new("smle_no1_mk3")
	_run_script(a, input_script)
	_run_script(b, input_script)
	var ev_a: Array = a.events()
	var ev_b: Array = b.events()
	assert_eq(ev_a.size(), ev_b.size())
	assert_greater(ev_a.size(), 0)
	for i in range(ev_a.size()):
		var ea: Dictionary = ev_a[i] as Dictionary
		var eb: Dictionary = ev_b[i] as Dictionary
		assert_eq(ea["event"], eb["event"])
		assert_in_delta(float(ea["t"]), float(eb["t"]), 0.0000001)
		assert_eq(ea["fx"], eb["fx"])
		assert_eq(ea["audio"], eb["audio"])
	var sa: Dictionary = a.current_state()
	var sb: Dictionary = b.current_state()
	assert_eq(sa.keys().size(), sb.keys().size())
	for key in sa.keys():
		if typeof(sa[key]) == TYPE_FLOAT:
			assert_in_delta(float(sa[key]), float(sb[key]), 0.0000001, "state %s deterministic" % key)
		else:
			assert_eq(sa[key], sb[key], "state %s deterministic" % key)
	for required_key in [
		"weapon_id", "state", "aim_blend", "sprint_blend", "fov_deg", "bolt_ready", "bolt_lift_deg",
		"bolt_travel_m", "rounds", "magazine_capacity", "reload_phase", "reload_elapsed",
		"mag_drop_m", "clip_visible", "clip_stage", "clip_rounds_pushed", "reload_pose",
		"trigger_pull", "buffered_fire", "buffer_remaining_s", "can_fire", "bayonet_hit_window",
	]:
		assert_has(sa, required_key)
	var drained: Array = a.drain_events()
	assert_eq(drained.size(), ev_a.size())
	assert_eq(a.events().size(), 0)
	var copy_events: Array = b.events()
	copy_events.clear()
	assert_eq(b.events().size(), ev_a.size(), "events() must return a defensive copy")

	# Variable step cadence converges to the same event times.
	var coarse: Variant = _run_fire_and_bolt(1.0 / 30.0)
	var fine: Variant = _run_fire_and_bolt(1.0 / 120.0)
	var c_lock: Array = _events_named(coarse.events(), "bolt_lock")
	var f_lock: Array = _events_named(fine.events(), "bolt_lock")
	assert_eq(c_lock.size(), 1)
	assert_eq(f_lock.size(), 1)
	var c_start: Array = _events_named(coarse.events(), "bolt_cycle_start")
	var f_start: Array = _events_named(fine.events(), "bolt_cycle_start")
	assert_eq(c_start.size(), 1)
	assert_eq(f_start.size(), 1)
	var c_span: float = float((c_lock[0] as Dictionary)["t"]) - float((c_start[0] as Dictionary)["t"])
	var f_span: float = float((f_lock[0] as Dictionary)["t"]) - float((f_start[0] as Dictionary)["t"])
	assert_in_delta(c_span, TimelineScript.BOLT_CYCLE_S, 0.002)
	assert_in_delta(f_span, TimelineScript.BOLT_CYCLE_S, 0.002)
	assert_in_delta(c_span, f_span, 0.002)


func _run_fire_and_bolt(dt: float) -> Variant:
	var tl := TimelineScript.new("gewehr_98")
	tl.request_fire()
	var guard := 0
	while tl.current_state()["state"] == "fire" and guard < 1000:
		tl.step(dt)
		guard += 1
	tl.request_bolt_cycle()
	guard = 0
	while tl.current_state()["state"] == "bolt_cycle" and guard < 1000:
		tl.step(dt)
		guard += 1
	return tl


func _run_script(tl: Variant, script: Array) -> void:
	var ads_down := false
	var sprint_down := false
	for step_def in script:
		var d: Dictionary = step_def as Dictionary
		if d.has("seconds"):
			var left: float = float(d["seconds"])
			var inp: Dictionary = d.get("input", {}) as Dictionary
			while left > 1e-9:
				var dt: float = minf(FRAME, left)
				tl.step(dt, inp)
				left -= dt
			continue
		var press: String = str(d.get("press", ""))
		match press:
			"ads":
				ads_down = true
				tl.request_ads(true)
			"ads_release":
				ads_down = false
				tl.request_ads(false)
			"fire":
				tl.request_fire()
			"bolt_cycle":
				tl.request_bolt_cycle()
			"reload":
				tl.request_reload()
			"cancel":
				tl.request_cancel()
			"sprint":
				sprint_down = true
				tl.request_sprint(true)
			"bayonet":
				tl.request_bayonet()
			"grenade":
				tl.request_grenade()
	var _unused := [ads_down, sprint_down]
