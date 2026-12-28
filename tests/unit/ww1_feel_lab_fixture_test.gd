extends "res://tests/framework/test_case.gd"

## Committed Rifle Feel Lab headless telemetry fixture checks: verifies the
## checked-in SMLE / Gewehr 98 telemetry matches the pure timeline rules,
## ww1_standards.json ranges, event ordering, sight alignment and zero drift.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const TELEMETRY_DIR := "res://lookdev/feel_lab/telemetry"


func _load_json(path: String) -> Dictionary:
	assert_true(FileAccess.file_exists(path), "missing expected file: %s" % path)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object: %s" % path)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _load_standards() -> Dictionary:
	return _load_json("res://docs/design/ww1_standards.json")


func test_feel_lab_files_and_telemetry_fixtures_exist() -> void:
	for path in [
		"res://game/src/rules/ww1_action_timeline.gd",
		"res://lookdev/feel_lab/feel_lab.tscn",
		"res://lookdev/feel_lab/feel_lab.gd",
		"res://lookdev/feel_lab/feel_rig.gd",
		"res://game/assets/ww1/characters/grip_poses.json",
		"res://game/assets/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb",
		"res://game/assets/ww1/weapons/gewehr_98/gewehr_98_lod0.glb",
		"res://game/assets/ww1/characters/british/british_rifleman_fp_arms.glb",
		"res://game/assets/ww1/characters/german/german_rifleman_fp_arms.glb",
		"res://lookdev/feel_lab/telemetry/smle_no1_mk3_sequence.json",
		"res://lookdev/feel_lab/telemetry/gewehr_98_sequence.json",
		"res://lookdev/feel_lab/telemetry/summary.json",
	]:
		assert_true(FileAccess.file_exists(path), "missing Feel Lab file %s" % path)
	var summary := _load_json(TELEMETRY_DIR.path_join("summary.json"))
	assert_eq(summary.get("schema"), "janus-ww1-rifle-feel-lab-telemetry-v1")
	assert_true(bool(summary.get("passed")))
	assert_eq(int((summary.get("weapons") as Array).size()), 2)


func test_fixture_checks_all_pass_and_match_timeline_rules() -> void:
	var standards := _load_standards()
	var anim: Dictionary = standards["animation"] as Dictionary
	var smle := _load_json(TELEMETRY_DIR.path_join("smle_no1_mk3_sequence.json"))
	var g98 := _load_json(TELEMETRY_DIR.path_join("gewehr_98_sequence.json"))
	for fixture in [smle, g98]:
		var f: Dictionary = fixture as Dictionary
		assert_eq(f.get("schema"), "janus-ww1-rifle-feel-lab-telemetry-v1")
		assert_true(bool(f.get("passed")), "telemetry fixture should pass")
		assert_eq(int(f.get("checks_failed")), 0)
		assert_greater_equal(int(f.get("checks_total")), 60)
		var checks: Array = f["checks"] as Array
		for item in checks:
			var c: Dictionary = item as Dictionary
			assert_true(bool(c["pass"]), "fixture check failed: %s" % str(c.get("name", "")))
		var timings: Dictionary = f["timings"] as Dictionary
		var raise_s := float(timings["ads_raise_rule_s"])
		var lower_s := float(timings["ads_lower_s"])
		var bolt_s := float(timings["bolt_cycle_s"])
		var reload_s := float(timings["reload_s"])
		var sprint_out_s := float(timings["sprint_out_to_fire_rule_s"])
		assert_in_delta(raise_s, TimelineScript.ADS_RAISE_S, 0.0002)
		assert_true(raise_s >= float(anim["ads_raise_s"][0]) and raise_s <= float(anim["ads_raise_s"][1]))
		assert_true(lower_s >= float(anim["ads_lower_s"][0]) and lower_s <= float(anim["ads_lower_s"][1]))
		assert_in_delta(lower_s, TimelineScript.ADS_LOWER_S, 1.0 / 60.0 + 0.001)
		assert_in_delta(bolt_s, TimelineScript.BOLT_CYCLE_S, 0.0002)
		assert_true(bolt_s >= float(anim["bolt_cycle_s"][0]) and bolt_s <= float(anim["bolt_cycle_s"][1]))
		assert_less_equal(float(timings["sprint_enter_rule_s"]), 0.25)
		assert_less_equal(sprint_out_s, float(anim["sprint_out_to_fire_s_max"]))
		assert_in_delta(sprint_out_s, TimelineScript.SPRINT_OUT_TO_FIRE_S, 0.0002)
		assert_in_delta(float(timings["shot_delay_s"]), TimelineScript.SHOT_FIRED_OFFSET_S, 0.0002)
		var phases: Dictionary = timings["bolt_phases_s"] as Dictionary
		assert_in_delta(float(phases["unlock"]), TimelineScript.BOLT_UNLOCK_S, 0.0002)
		assert_in_delta(float(phases["pull_back"]), TimelineScript.BOLT_BACK_S, 0.0002)
		assert_in_delta(float(phases["push_forward"]), TimelineScript.BOLT_FORWARD_S, 0.0002)
		assert_in_delta(float(phases["lock"]), TimelineScript.BOLT_LOCK_S, 0.0002)
		var sections: Dictionary = f["sections"] as Dictionary
		var align: Dictionary = sections["ads_alignment"] as Dictionary
		assert_less_equal(float(align["base_align_error_m"]), 0.00001)
		assert_less_equal(float(align["live_align_error_m"]), 0.002)
		assert_in_delta(float(align["base_eye_relief_m"]), 0.20, 0.0005)
		assert_true(bool(align["front_forward_of_rear"]))
		var sl: Dictionary = sections["sightline"] as Dictionary
		assert_true(bool(sl["clear"]))
		assert_eq(int(sl["hits"]), 0)
		var zero: Dictionary = (sections["crouch_landing"] as Dictionary)["zero_drift"] as Dictionary
		for vec_key in ["feel_pos", "viewmodel_origin"]:
			var arr: Array = zero[vec_key] as Array
			for v in arr:
				assert_in_delta(float(v), 0.0, 0.0001, "%s must settle to zero" % vec_key)
		var pivot_arr: Array = zero["camera_pivot_pos"] as Array
		assert_in_delta(float(pivot_arr[0]), 0.0, 0.0001)
		assert_in_delta(float(pivot_arr[1]), 1.6, 0.0005)
		assert_in_delta(float(pivot_arr[2]), 0.0, 0.0001)
		assert_in_delta(float(zero["fov_deg"]), 74.0, 0.001)
		assert_in_delta(float(zero["aim_blend"]), 0.0, 0.0001)
		assert_in_delta(float(zero["sprint_blend"]), 0.0, 0.0001)
		var bolt_events: Array = (sections["bolt_cycle"] as Dictionary)["events"] as Array
		var bolt_names: Array = []
		for item in bolt_events:
			bolt_names.append(str((item as Dictionary)["event"]))
		assert_eq(bolt_names, ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"])
		for item in bolt_events:
			var ev: Dictionary = item as Dictionary
			assert_true(str(ev["audio"]) != "", "bolt event should carry audio hook cue")
		var reload_sec: Dictionary = sections["reload"] as Dictionary
		var reload_events: Array = reload_sec["events"] as Array
		assert_true(_all_ordered(reload_events))
		assert_true((reload_events as Array).size() >= 12)
		var crouch_sec: Dictionary = sections["crouch_landing"] as Dictionary
		assert_less(float(crouch_sec["crouch_eye_m"]), float(crouch_sec["stand_eye_m"]) - 0.3)
		assert_less(float(crouch_sec["landing_dip_peak_m"]), -0.01)
		# Every event carries deterministic fx/audio hook metadata fields.
		var sp: Dictionary = (sections["sprint_fire"] as Dictionary)
		var sp_events: Array = sp["events"] as Array
		for item in sp_events:
			var e: Dictionary = item as Dictionary
			assert_has(e, "audio")
			assert_has(e, "fx")
			assert_has(e, "event")
	var smle_reload: Dictionary = (smle["sections"] as Dictionary)["reload"] as Dictionary
	var g98_reload: Dictionary = (g98["sections"] as Dictionary)["reload"] as Dictionary
	assert_in_delta(float(smle_reload["max_mag_drop_m"]), 0.14, 0.001)
	assert_true(bool(g98_reload["saw_clip"]))
	assert_eq(int(g98_reload["max_clip_rounds_pushed"]), 5)
	assert_eq(smle_reload["max_clip_rounds_pushed"], 0)
	assert_true(float((smle["timings"] as Dictionary)["reload_s"]) >= float(anim["reload_s"]["detachable_magazine"][0]))
	assert_true(float((smle["timings"] as Dictionary)["reload_s"]) <= float(anim["reload_s"]["detachable_magazine"][1]))
	assert_true(float((g98["timings"] as Dictionary)["reload_s"]) >= float(anim["reload_s"]["bolt_stripper_clip"][0]))
	assert_true(float((g98["timings"] as Dictionary)["reload_s"]) <= float(anim["reload_s"]["bolt_stripper_clip"][1]))
	assert_eq(int((smle["spec"] as Dictionary)["magazine_capacity"]), 10)
	assert_eq(int((g98["spec"] as Dictionary)["magazine_capacity"]), 5)


func _all_ordered(events: Array) -> bool:
	for i in range(1, events.size()):
		if float((events[i] as Dictionary)["t"]) + 0.00001 < float((events[i - 1] as Dictionary)["t"]):
			return false
	return true
