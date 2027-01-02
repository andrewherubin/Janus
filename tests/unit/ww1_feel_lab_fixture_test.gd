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
		"res://lookdev/feel_lab/feel_audio.gd",
		"res://game/assets/eras/ww1/characters/grip_poses.json",
		"res://game/assets/eras/ww1/audio/ww1_audio_manifest.json",
		"res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb",
		"res://game/assets/eras/ww1/weapons/gewehr_98/gewehr_98_lod0.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_fp_arms.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_fp_arms.glb",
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
		assert_greater_equal(int(f.get("checks_total")), 100)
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
		assert_less_equal(float(align["live_align_error_m"]), 0.001)
		assert_in_delta(float(align["base_eye_relief_m"]), 0.20, 0.0005)
		assert_true(bool(align["front_forward_of_rear"]))
		assert_true(bool(align["sight_calibrated"]), "ADS uses calibrated notch/front-post anchors")
		assert_less_equal(float(align["max_offset_pct_viewport"]), 1.0)
		assert_less_equal(float(align["aspect_sweep_max_offset_pct"]), 1.0)
		assert_less_equal(float(align["live_align_angle_deg"]), 0.05)
		var hip_idle: Dictionary = sections["hip_alignment_idle"] as Dictionary
		assert_less_equal(absf(float(hip_idle["base_yaw_deg"])), 3.0, "hip muzzle points nearly straight ahead")
		assert_less_equal(absf(float(hip_idle["base_pitch_deg"])), 6.0)
		var hip_sprint: Dictionary = sections["hip_alignment_sprint"] as Dictionary
		assert_less_equal(absf(float(hip_sprint["live_yaw_deg"])), 15.0)
		assert_less_equal(float(hip_sprint["live_pitch_deg"]), -5.0, "sprint carry lowers muzzle")
		var ads_cm: Dictionary = sections["ads_alignment_crouched_moving"] as Dictionary
		assert_less_equal(float(ads_cm["live_align_error_m"]), 0.001)
		assert_less_equal(float(ads_cm["max_offset_pct_viewport"]), 1.0)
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


func test_fixture_audio_integration_matches_manifest_and_timeline() -> void:
	var manifest := _load_json("res://game/assets/eras/ww1/audio/ww1_audio_manifest.json")
	var event_ids: Dictionary = {}
	for ev in (manifest.get("events", []) as Array):
		event_ids[str((ev as Dictionary).get("event_id", ""))] = true
	var smle := _load_json(TELEMETRY_DIR.path_join("smle_no1_mk3_sequence.json"))
	var g98 := _load_json(TELEMETRY_DIR.path_join("gewehr_98_sequence.json"))
	for pair in [[smle, "smle"], [g98, "gew98"]]:
		var fixture: Dictionary = pair[0] as Dictionary
		var prefix: String = str(pair[1])
		var sections: Dictionary = fixture["sections"] as Dictionary
		var audio: Dictionary = sections["audio"] as Dictionary
		assert_true(bool(audio.get("initialized", false)), "audio runtime should initialize in fixture")
		assert_eq(str(audio.get("init_error", "")), "")
		var pre: Dictionary = audio.get("preload", {}) as Dictionary
		assert_eq(int(pre.get("loaded", 0)), 213)
		assert_eq(int(pre.get("total", 0)), 213)
		assert_eq((pre.get("failures", []) as Array).size(), 0)
		assert_eq((audio.get("missing_assets", []) as Array).size(), 0)
		assert_eq((audio.get("manifest_errors", []) as Array).size(), 0)
		assert_eq((audio.get("bus_errors", []) as Array).size(), 0)
		var limiter: Dictionary = audio.get("limiter", {}) as Dictionary
		assert_true(bool(limiter.get("present", false)))
		assert_true(bool(limiter.get("hard_cap_ok", false)))
		assert_in_delta(float(limiter.get("ceiling_db", 0.0)), -1.0, 0.001)
		assert_true(bool(audio.get("listener_attached", false)))
		var counts: Dictionary = audio.get("ledger_counts", {}) as Dictionary
		assert_greater_equal(int(counts.get("timeline_records", 0)), 35)
		assert_greater_equal(int(counts.get("footstep_records", 0)), 5)
		assert_greater_equal(int(counts.get("landing_records", 0)), 1)
		assert_greater_equal(int(counts.get("played_layers", 0)), 30)
		var stats: Dictionary = audio.get("stats", {}) as Dictionary
		assert_eq(int(stats.get("dropped_missing", 0)), 0)
		assert_eq(int(stats.get("dropped_unknown", 0)), 0)
		assert_greater(int(stats.get("played_2d", 0)) + int(stats.get("played_3d", 0)), 20)
		var mix_buses: Dictionary = sections["mix_buses"] as Dictionary
		assert_less_equal(float((mix_buses["Master"] as Dictionary).get("volume_db", 0.0)), -4.0)
		assert_less_equal(float((mix_buses["SFX"] as Dictionary).get("volume_db", 0.0)), -5.0)
		assert_less_equal(float((mix_buses["SFX.Weapons"] as Dictionary).get("volume_db", 0.0)), -2.5)
		assert_less_equal(float((mix_buses["SFX.Foley"] as Dictionary).get("volume_db", 0.0)), -4.0)
		assert_less_equal(float((mix_buses["SFX.DistantBattle"] as Dictionary).get("volume_db", 0.0)), -3.0)
		assert_true(((mix_buses["SFX.DistantBattle"] as Dictionary).get("effects", []) as Array).has("AudioEffectLowPassFilter"))
		# Logical fire alias expands to near close + tail (no duplicate mechanical bolt layer).
		var fire: Dictionary = sections["audio_fire"] as Dictionary
		assert_true(bool(fire.get("played", false)))
		var fire_maps: Array = fire.get("mappings", []) as Array
		assert_eq(fire_maps.size(), 1)
		var fm: Dictionary = fire_maps[0] as Dictionary
		assert_eq(str(fm.get("event_id", "")), "weapon.%s.fire" % prefix)
		assert_false(bool(fm.get("mechanical", false)))
		var fire_layers: Array = fm.get("layers", []) as Array
		assert_eq(fire_layers.size(), 2)
		assert_eq(str((fire_layers[0] as Dictionary).get("event_id", "")), "weapon.%s.fire.close" % prefix)
		assert_eq(str((fire_layers[1] as Dictionary).get("event_id", "")), "weapon.%s.fire.tail" % prefix)
		for layer in fire_layers:
			var ld: Dictionary = layer as Dictionary
			assert_true(bool(ld.get("played", false)), "fire layer played")
			assert_less_equal(float(ld.get("volume_db", 0.0)), 0.0, "fire layer soft gain")
			assert_has(event_ids, str(ld.get("event_id", "")))
		# Bolt event order + mapped real audio events, thinned by soft-mix caps.
		var bolt_audio: Array = sections["audio_bolt"] as Array
		var expected_bolt_events := ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"]
		var expected_bolt_maps := [
			"weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix,
			"weapon.%s.bolt.cycle" % prefix, "impact.metal",
			"weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix,
		]
		assert_eq(bolt_audio.size(), 6)
		var bolt_foley_played := 0
		for i in range(mini(bolt_audio.size(), 6)):
			var rec: Dictionary = bolt_audio[i] as Dictionary
			assert_eq(str(rec.get("timeline_event", "")), expected_bolt_events[i])
			var maps: Array = rec.get("mappings", []) as Array
			assert_eq(maps.size(), 1)
			var bm: Dictionary = maps[0] as Dictionary
			assert_eq(str(bm.get("event_id", "")), expected_bolt_maps[i])
			for layer in (bm.get("layers", []) as Array):
				assert_has(event_ids, str((layer as Dictionary).get("event_id", "")))
			if str(rec.get("timeline_event", "")) == "casing_eject":
				assert_true(bool(bm.get("played", false)), "casing impact plays")
			elif bool(bm.get("played", false)):
				bolt_foley_played += 1
			else:
				assert_true(str(bm.get("reason", "")) in ["cooldown", "concurrency_cap"], "bolt foley thinned")
		assert_true(bolt_foley_played >= 2 and bolt_foley_played < 5, "repeated bolt foley thinned (3 of 5 phases)")
		# Reload phase audio coverage (every event maps; duplicate foley thinned).
		var reload_audio: Array = sections["audio_reload"] as Array
		var reload_names: Array = []
		var reload_played := 0
		for rec in reload_audio:
			var rr: Dictionary = rec as Dictionary
			if str(rr.get("kind", "")) != "timeline":
				continue
			reload_names.append(str(rr.get("timeline_event", "")))
			if bool(rr.get("played", false)):
				reload_played += 1
			var maps2: Array = rr.get("mappings", []) as Array
			assert_greater_equal(maps2.size(), 1)
			for m in maps2:
				var mm: Dictionary = m as Dictionary
				assert_has(event_ids, str(mm.get("event_id", "")))
				for layer in (mm.get("layers", []) as Array):
					assert_has(event_ids, str((layer as Dictionary).get("event_id", "")))
		assert_greater_equal(reload_played, 8)
		var expected_reload_names: Array = [
			"reload_start", "bolt_unlock", "bolt_back", "bolt_open",
		]
		if prefix == "smle":
			expected_reload_names.append_array([
				"mag_release", "mag_drop", "mag_fetch", "mag_insert", "mag_seated",
				"bolt_forward", "bolt_lock", "reload_ready",
			])
			assert_eq(str(((sections["audio_reload"] as Array)[4] as Dictionary).get("mappings", [])[0].get("event_id", "")), "gear.rattle.sprint")
		else:
			expected_reload_names.append_array([
				"clip_guide", "clip_insert", "round_push", "round_push", "round_push",
				"round_push", "round_push", "clip_eject", "bolt_forward", "bolt_lock",
				"reload_ready",
			])
		assert_eq(reload_names, expected_reload_names)
		var dry: Dictionary = sections["audio_dry_click"] as Dictionary
		assert_true(bool(dry.get("played", false)))
		var dry_maps: Array = dry.get("mappings", []) as Array
		assert_eq(dry_maps.size(), 1)
		var dm: Dictionary = dry_maps[0] as Dictionary
		assert_eq(str(dm.get("event_id", "")), "weapon.%s.dry_fire" % prefix)
		assert_true(bool(dm.get("played", false)))
		var landing: Dictionary = sections["audio_landing"] as Dictionary
		assert_true(bool(landing.get("played", false)))
		var land_maps: Array = landing.get("mappings", []) as Array
		assert_eq(land_maps.size(), 2)
		assert_eq(str((land_maps[0] as Dictionary).get("event_id", "")), "impact.mud")
		assert_eq(str((land_maps[1] as Dictionary).get("event_id", "")), "gear.rattle.sprint")
		var steps: Dictionary = sections["audio_footsteps"] as Dictionary
		assert_greater_equal(int(steps.get("mud_count", 0)), 3)
		assert_greater_equal(int(steps.get("duckboard_count", 0)), 2)
		for rec in (steps.get("records", []) as Array):
			var sr: Dictionary = rec as Dictionary
			assert_true(bool(sr.get("played", false)), "footstep audio played")


func test_fixture_manipulation_contacts_and_no_stuck_states() -> void:
	var smle := _load_json(TELEMETRY_DIR.path_join("smle_no1_mk3_sequence.json"))
	var g98 := _load_json(TELEMETRY_DIR.path_join("gewehr_98_sequence.json"))
	for fixture in [smle, g98]:
		var f: Dictionary = fixture as Dictionary
		var sections: Dictionary = f["sections"] as Dictionary
		var bolt: Dictionary = sections["bolt_cycle"] as Dictionary
		assert_less_equal(float(bolt.get("max_ik_error_m", 1.0)), 0.003)
		assert_less_equal(float(bolt.get("max_weapon_pose_error_m", 1.0)), 0.001)
		var bm: Dictionary = bolt["manipulation"] as Dictionary
		for key in ["unlock_early", "unlock_closed", "pull_back_mid", "push_forward_mid", "lock_contact", "lock_end", "post_cycle"]:
			assert_has(bm, key)
		assert_less_equal(float((bm["unlock_closed"] as Dictionary)["contact_error_m"]), 0.035)
		assert_greater_equal(float((bm["unlock_closed"] as Dictionary)["finger_closed"]), 0.95)
		assert_less_equal(float((bm["pull_back_mid"] as Dictionary)["contact_error_m"]), 0.035)
		assert_less_equal(float((bm["push_forward_mid"] as Dictionary)["contact_error_m"]), 0.035)
		assert_less_equal(float((bm["lock_contact"] as Dictionary)["contact_error_m"]), 0.035)
		assert_less_equal(float((bm["lock_end"] as Dictionary)["right_wrist_grip_error_m"]), 0.012)
		assert_less_equal(float((bm["pull_back_mid"] as Dictionary)["left_palm_fore_error_m"]), 0.02)
		var post: Dictionary = bm["post_cycle"] as Dictionary
		assert_eq(str(post["mode"]), "grip")
		assert_false(bool(post["active"]))
		assert_less_equal(float(post["right_wrist_grip_error_m"]), 0.002)
		var reload_sec: Dictionary = sections["reload"] as Dictionary
		assert_less_equal(float(reload_sec.get("max_ik_error_m", 1.0)), 0.003)
		assert_less_equal(float(reload_sec.get("max_left_palm_fore_error_m", 1.0)), 0.03)
		var rm: Dictionary = reload_sec["manipulation"] as Dictionary
		var wid: String = str(f["weapon_id"])
		if wid == "smle_no1_mk3":
			for key in ["mag_drop_mid", "mag_fetch_late", "mag_insert_mid", "mag_insert_late", "mag_seat_late", "bolt_close_mid", "ready_end"]:
				assert_has(rm, key)
			assert_true(bool((rm["mag_fetch_late"] as Dictionary)["fresh_mag_visible"]))
			assert_true(bool((rm["mag_insert_mid"] as Dictionary)["fresh_mag_visible"]))
			assert_false(bool((rm["ready_end"] as Dictionary)["fresh_mag_visible"]))
			assert_less_equal(float((rm["mag_drop_mid"] as Dictionary)["contact_error_m"]), 0.04)
			assert_less_equal(float((rm["mag_insert_mid"] as Dictionary)["contact_error_m"]), 0.04)
			assert_less_equal(float((rm["bolt_close_mid"] as Dictionary)["contact_error_m"]), 0.035)
			assert_less_equal(float((rm["ready_end"] as Dictionary)["right_wrist_grip_error_m"]), 0.012)
		else:
			for key in ["clip_guide_mid", "clip_insert_mid", "round_push_mid", "clip_eject_early", "clip_eject_late", "bolt_close_mid", "ready_end"]:
				assert_has(rm, key)
			assert_true(bool((rm["clip_guide_mid"] as Dictionary)["clip_visible"]))
			assert_true(bool((rm["clip_insert_mid"] as Dictionary)["clip_visible"]))
			assert_less_equal(float((rm["clip_guide_mid"] as Dictionary)["contact_error_m"]), 0.04)
			assert_less_equal(float((rm["clip_insert_mid"] as Dictionary)["contact_error_m"]), 0.04)
			assert_less_equal(float((rm["round_push_mid"] as Dictionary)["contact_error_m"]), 0.045)
			assert_greater_equal(int((rm["round_push_mid"] as Dictionary)["clip_rounds_pushed"]), 1)
			assert_less_equal(float((rm["bolt_close_mid"] as Dictionary)["contact_error_m"]), 0.035)
			assert_less_equal(float((rm["ready_end"] as Dictionary)["right_wrist_grip_error_m"]), 0.012)


func _all_ordered(events: Array) -> bool:
	for i in range(1, events.size()):
		if float((events[i] as Dictionary)["t"]) + 0.00001 < float((events[i - 1] as Dictionary)["t"]):
			return false
	return true
