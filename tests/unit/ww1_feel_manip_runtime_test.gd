extends "res://tests/framework/test_case.gd"

## Headless runtime test driving the actual Rifle Feel Lab scene for both
## weapons: verifies audio runtime bridge wiring, right-hand bolt manipulation
## contacts/returns, SMLE magazine / G98 stripper-clip reload manipulation,
## left-hand support, IK bounds, real audio dispatch and clean teardown.

const FRAME := 1.0 / 60.0
const SCENE_PATH := "res://lookdev/feel_lab/feel_lab.tscn"


func test_feel_lab_runtime_bolt_and_reload_manipulation_for_both_weapons() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var before_children: int = tree.root.get_child_count()
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	assert_is_not_null(packed)
	if packed == null:
		return
	var lab: Node3D = packed.instantiate() as Node3D
	tree.root.add_child(lab)
	if lab._audio == null:
		lab._ready()
	assert_eq(tree.root.get_child_count(), before_children + 1)
	assert_true(bool(lab._audio_ready), "Feel Lab audio bridge should initialize")
	assert_true(lab._audio != null and bool(lab._audio.initialized))
	assert_true(bool((lab._audio.snapshot().get("limiter", {}) as Dictionary).get("hard_cap_ok", false)))
	for weapon_id in ["smle_no1_mk3", "gewehr_98"]:
		var prefix: String = "smle" if weapon_id == "smle_no1_mk3" else "gew98"
		var capacity: int = 10 if weapon_id == "smle_no1_mk3" else 5
		# --- Bolt cycle manipulation + audio events
		lab._reset_simulation(weapon_id)
		lab._adv(10)
		var grip_m: Dictionary = lab._rig.measure_manipulation()
		assert_eq(str(grip_m["mode"]), "grip")
		assert_less_equal(float(grip_m["right_wrist_grip_error_m"]), 0.002)
		lab._timeline.request_fire()
		for i in range(40):
			if int(lab._last_snapshot.get("rounds", capacity)) == capacity - 1:
				break
			lab.advance_frame(FRAME)
		assert_eq(int(lab._last_snapshot["rounds"]), capacity - 1)
		for i in range(30):
			if str(lab._last_snapshot.get("state", "")) == "hip" and not bool(lab._last_snapshot.get("bolt_ready", true)):
				break
			lab.advance_frame(FRAME)
		var audio_before: int = lab._audio.ledger.size()
		lab._timeline.request_bolt_cycle()
		var saw_closed: bool = false
		var saw_pull: bool = false
		var saw_push: bool = false
		var saw_lock: bool = false
		var max_ik: float = 0.0
		var max_left_err: float = 0.0
		for i in range(120):
			if str(lab._last_snapshot.get("state", "")) == "hip" and bool(lab._last_snapshot.get("bolt_ready", false)) and i > 0:
				break
			lab.advance_frame(FRAME)
			var m: Dictionary = lab._rig.measure_manipulation()
			var ik: Dictionary = lab._rig.measure_ik()
			max_ik = maxf(max_ik, float(ik["ik_error_max_m"]))
			max_left_err = maxf(max_left_err, float(m["left_palm_fore_error_m"]))
			var ph: String = str(lab._last_snapshot.get("bolt_phase", ""))
			var pp: float = float(lab._last_snapshot.get("bolt_phase_progress", 0.0))
			if ph == "unlock" and pp >= 0.85:
				saw_closed = true
				assert_eq(str(m["contact_kind"]), "bolt")
				assert_less_equal(float(m["contact_error_m"]), 0.035)
				assert_greater_equal(float(m["finger_closed"]), 0.95)
			elif ph == "pull_back" and pp >= 0.5:
				saw_pull = true
				assert_less_equal(float(m["contact_error_m"]), 0.035)
			elif ph == "push_forward" and pp >= 0.5:
				saw_push = true
				assert_less_equal(float(m["contact_error_m"]), 0.035)
			elif ph == "lock" and pp >= 0.4 and pp <= 0.60:
				saw_lock = true
				assert_less_equal(float(m["contact_error_m"]), 0.035)
		assert_true(saw_closed and saw_pull and saw_push and saw_lock, "bolt phase samples should be reached")
		assert_less_equal(max_ik, 0.003)
		assert_less_equal(max_left_err, 0.02)
		var after_m: Dictionary = lab._rig.measure_manipulation()
		assert_eq(str(after_m["mode"]), "grip")
		assert_less_equal(float(after_m["right_wrist_grip_error_m"]), 0.002)
		var bolt_records: Array = lab._audio.ledger.slice(audio_before)
		var mapped: Array = []
		for rec in bolt_records:
			var eid: String = str(((rec["mappings"] as Array)[0] as Dictionary).get("event_id", ""))
			mapped.append(eid)
		assert_eq(mapped, [
			"weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix,
			"weapon.%s.bolt.cycle" % prefix, "impact.metal",
			"weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix,
		])
		# --- Reload manipulation + audio events
		lab._reset_simulation(weapon_id, capacity - 1)
		lab._adv(5)
		var reload_audio_before: int = lab._audio.ledger.size()
		lab._timeline.request_reload()
		var saw_mag_or_clip_contact: bool = false
		var saw_fresh_or_clip: bool = false
		var saw_close_contact: bool = false
		var max_reload_ik: float = 0.0
		var max_reload_left: float = 0.0
		for i in range(320):
			if str(lab._last_snapshot.get("state", "")) == "hip" and int(lab._last_snapshot.get("rounds", 0)) == capacity:
				break
			lab.advance_frame(FRAME)
			var rm: Dictionary = lab._rig.measure_manipulation()
			var rik: Dictionary = lab._rig.measure_ik()
			max_reload_ik = maxf(max_reload_ik, float(rik["ik_error_max_m"]))
			max_reload_left = maxf(max_reload_left, float(rm["left_palm_fore_error_m"]))
			var rph: String = str(lab._last_snapshot.get("reload_phase", ""))
			var rpp: float = float(lab._last_snapshot.get("reload_phase_progress", 0.0))
			if weapon_id == "smle_no1_mk3":
				if rph == "mag_insert" and rpp >= 0.5:
					assert_less_equal(float(rm["contact_error_m"]), 0.04)
					saw_mag_or_clip_contact = true
					if bool(rm["fresh_mag_visible"]):
						saw_fresh_or_clip = true
			else:
				if rph == "clip_insert" and rpp >= 0.5:
					assert_less_equal(float(rm["contact_error_m"]), 0.04)
					saw_mag_or_clip_contact = true
					if bool(rm["clip_visible"]):
						saw_fresh_or_clip = true
			if rph == "bolt_close" and rpp >= 0.5:
				assert_less_equal(float(rm["contact_error_m"]), 0.035)
				assert_greater_equal(float(rm["finger_closed"]), 0.95)
				saw_close_contact = true
		assert_true(saw_mag_or_clip_contact, "%s reload hand should contact mag/clip" % weapon_id)
		assert_true(saw_fresh_or_clip, "%s reload should show fresh mag/clip" % weapon_id)
		assert_true(saw_close_contact, "%s reload hand should close bolt" % weapon_id)
		assert_less_equal(max_reload_ik, 0.003)
		assert_less_equal(max_reload_left, 0.03)
		assert_eq(int(lab._last_snapshot["rounds"]), capacity)
		var done_m: Dictionary = lab._rig.measure_manipulation()
		assert_eq(str(done_m["mode"]), "grip")
		assert_less_equal(float(done_m["right_wrist_grip_error_m"]), 0.002)
		assert_false(bool(done_m["fresh_mag_visible"]))
		var reload_mapped: Array = []
		for rec in lab._audio.ledger.slice(reload_audio_before):
			if str((rec as Dictionary).get("kind", "")) == "timeline":
				reload_mapped.append(str(((rec as Dictionary).get("mappings", [])[0] as Dictionary).get("event_id", "")))
		assert_true(reload_mapped.has("weapon.smle.clip.insert") if weapon_id == "smle_no1_mk3" else reload_mapped.has("weapon.gew98.clip.insert"))
		assert_true(reload_mapped.has("weapon.%s.bolt.cycle" % prefix))
		lab._reset_simulation(weapon_id)
		lab._adv(10)
	# Stop audio before freeing so no playback survives teardown.
	if lab._audio != null:
		lab._audio.quiesce()
	lab.free()
	assert_eq(tree.root.get_child_count(), before_children, "Feel Lab teardown must free audio/rig/range nodes")
