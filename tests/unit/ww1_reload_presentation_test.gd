extends "res://tests/framework/test_case.gd"

## Deterministic pure-timeline tests for the improved reload presentation:
## exact rule timings/phase order, eased reload pose envelope (no snaps),
## ammo/round event timing, cancel/interrupt consistency for both weapons.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const FRAME := 1.0 / 60.0

const SMLE_PHASES := ["bolt_open", "mag_release", "mag_drop", "mag_fetch", "mag_insert", "mag_seat", "bolt_close", "ready"]
const G98_PHASES := ["bolt_open", "clip_guide", "clip_insert", "round_push", "clip_eject", "bolt_close", "ready"]
const SMLE_EVENTS := [
	"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "mag_release", "mag_drop",
	"mag_fetch", "mag_insert", "mag_seated", "bolt_forward", "bolt_lock", "reload_ready",
]
const G98_EVENTS := [
	"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "clip_guide", "clip_insert",
	"round_push", "round_push", "round_push", "round_push", "round_push", "clip_eject",
	"bolt_forward", "bolt_lock", "reload_ready",
]


func _run_reload(weapon_id: String, duration: float, expected_phases: Array, expected_events: Array) -> void:
	var capacity: int = int(TimelineScript.timeline_for(weapon_id)["magazine_capacity"])
	var tl: RefCounted = TimelineScript.new(weapon_id, capacity - 1)
	tl.drain_events()
	assert_true(bool(tl.request_reload()["accepted"]))
	var phases: Array = []
	var max_pose_step: float = 0.0
	var max_pose: float = 0.0
	var prev_pose: float = 0.0
	var prev_phase: String = ""
	var phase_first: Dictionary = {}
	var phase_last: Dictionary = {}
	var mid_rounds_max: int = 0
	var max_mag_drop: float = 0.0
	var max_clip_pushed: int = 0
	var saw_clip: bool = false
	var frames: int = 0
	var end_t: float = -1.0
	var mid_pose_increasing_ok: bool = true
	for i in range(240):
		var snap_in: Dictionary = tl.current_state()
		var cur_phase: String = str(snap_in.get("reload_phase", ""))
		if cur_phase != "":
			if cur_phase != prev_phase:
				phases.append(cur_phase)
				if not phase_first.has(cur_phase):
					phase_first[cur_phase] = float(snap_in.get("reload_elapsed", 0.0))
				prev_phase = cur_phase
			phase_last[cur_phase] = float(snap_in.get("reload_elapsed", 0.0))
		var snap: Dictionary = tl.step(FRAME, {})
		frames += 1
		if str(snap.get("state", "")) != "reload":
			end_t = float(frames) * FRAME
			break
		max_pose = maxf(max_pose, float(snap["reload_pose"]))
		max_pose_step = maxf(max_pose_step, absf(float(snap["reload_pose"]) - prev_pose))
		if float(snap["reload_elapsed"]) < 0.30 and float(snap["reload_pose"]) + 1e-6 < prev_pose:
			mid_pose_increasing_ok = false
		prev_pose = float(snap["reload_pose"])
		mid_rounds_max = maxi(mid_rounds_max, int(snap.get("rounds", 0)))
		max_mag_drop = maxf(max_mag_drop, float(snap.get("mag_drop_m", 0.0)))
		if bool(snap.get("clip_visible", false)):
			saw_clip = true
		max_clip_pushed = maxi(max_clip_pushed, int(snap.get("clip_rounds_pushed", 0)))
	var events: Array = tl.drain_events()
	var names: Array = []
	var ready_t: float = -1.0
	for ev_v in events:
		var ev: Dictionary = ev_v as Dictionary
		names.append(str(ev["event"]))
		if str(ev["event"]) == "reload_ready":
			ready_t = float(ev["t"])
	assert_eq(phases, expected_phases, "%s reload phase order" % weapon_id)
	assert_eq(names, expected_events, "%s reload event order" % weapon_id)
	assert_in_delta(ready_t, duration, 2.0 * FRAME + 0.002, "%s reload_ready rule timing" % weapon_id)
	assert_in_delta(end_t, duration, 2.0 * FRAME + 0.03, "%s reload observed duration" % weapon_id)
	assert_true(max_pose >= 0.999, "%s reload pose reaches full lowered/canted pose" % weapon_id)
	assert_true(mid_pose_increasing_ok, "%s reload pose enters smoothly without reversal" % weapon_id)
	assert_less(max_pose_step, 0.10, "%s reload pose envelope has no snap (max step %.3f)" % [weapon_id, max_pose_step])
	assert_eq(mid_rounds_max, capacity - 1, "%s rounds must not refill before reload_ready" % weapon_id)
	assert_eq(int(tl.current_state()["rounds"]), capacity, "%s rounds refill at completion" % weapon_id)
	assert_true(bool(tl.current_state()["bolt_ready"]), "%s bolt ready after reload" % weapon_id)
	assert_in_delta(float(tl.current_state()["reload_pose"]), 0.0, 0.0001, "%s pose returns to hip" % weapon_id)
	assert_in_delta(float(tl.current_state()["mag_drop_m"]), 0.0, 0.0001, "%s magazine returns home" % weapon_id)
	assert_false(bool(tl.current_state()["clip_visible"]), "%s clip hidden after reload" % weapon_id)
	if weapon_id == "smle_no1_mk3":
		assert_in_delta(max_mag_drop, TimelineScript.SMLE_MAG_DROP_M, 0.001)
		assert_false(saw_clip)
		assert_eq(max_clip_pushed, 0)
		assert_has(phase_first, "bolt_open")
		assert_has(phase_first, "mag_fetch")
		assert_has(phase_first, "bolt_close")
		assert_has(phase_first, "ready")
		assert_true(float(phase_first["bolt_open"]) <= 0.03)
		assert_true(float(phase_first["bolt_close"]) >= 1.70 and float(phase_first["bolt_close"]) <= 1.80)
		assert_true(float(phase_first["ready"]) >= 2.05 and float(phase_first["ready"]) <= 2.15)
	else:
		assert_true(saw_clip, "G98 stripper clip prop should appear")
		assert_eq(max_clip_pushed, 5)
		assert_in_delta(max_mag_drop, 0.0, 0.0001)
		assert_has(phase_first, "clip_guide")
		assert_has(phase_first, "round_push")
		assert_has(phase_first, "clip_eject")
		assert_true(float(phase_first["clip_guide"]) <= 0.40)
		assert_true(float(phase_first["ready"]) >= 2.20 and float(phase_first["ready"]) <= 2.28)


func test_smle_reload_timeline_phases_pose_and_ammo() -> void:
	_run_reload("smle_no1_mk3", TimelineScript.RELOAD_SMLE_S, SMLE_PHASES, SMLE_EVENTS)


func test_g98_reload_timeline_phases_clip_pose_and_ammo() -> void:
	_run_reload("gewehr_98", TimelineScript.RELOAD_G98_S, G98_PHASES, G98_EVENTS)


func test_reload_cancel_and_commit_consistency_both_weapons() -> void:
	for pair in [["smle_no1_mk3", 10], ["gewehr_98", 5]]:
		var wid: String = str(pair[0])
		var cap: int = int(pair[1])
		var tl: RefCounted = TimelineScript.new(wid, cap - 2)
		assert_true(bool(tl.request_reload()["accepted"]))
		for i in range(4):
			tl.step(FRAME, {})
		assert_true(bool(tl.current_state()["reload_interruptible"]))
		assert_true(float(tl.current_state()["reload_pose"]) > 0.0)
		var cancel: Dictionary = tl.request_cancel()
		assert_true(bool(cancel["accepted"]))
		var after: Dictionary = tl.current_state()
		assert_eq(str(after["state"]), "hip")
		assert_eq(int(after["rounds"]), cap - 2, "cancelled reload leaves rounds unchanged")
		assert_in_delta(float(after["reload_pose"]), 0.0, 0.0001, "cancelled reload returns pose to hip")
		assert_false(bool(after["clip_visible"]))
		assert_in_delta(float(after["mag_drop_m"]), 0.0, 0.0001)
		# Committed reload denies cancel/sprint consistently.
		assert_true(bool(tl.request_reload()["accepted"]))
		tl.step(0.6, {})
		var late_cancel: Dictionary = tl.request_cancel()
		assert_false(bool(late_cancel["accepted"]))
		assert_eq(str(late_cancel["reason"]), "reload_committed")
		var late_sprint: Dictionary = tl.request_sprint(true)
		assert_false(bool(late_sprint["accepted"]))
		assert_eq(str(late_sprint["reason"]), "reload_committed")
		assert_eq(str(tl.current_state()["state"]), "reload")
