extends SceneTree

## Headless end-to-end probe for the generic mission_flow host with the real
## WW1 trench runtime: contract/era data config -> runtime scene configure ->
## mission_ready -> real _finish_mission result -> GameState progression /
## permadeath / journal -> results scene handoff.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_flow_probe.gd

const SCENE_PATH := "res://game/src/ui/mission_flow.tscn"
const SAVE_PATH := "user://probe_mission_flow_save.json"
const JOURNAL_PATH := "user://probe_mission_flow_journal.json"

var _report: Dictionary = {"ok": true, "cases": [], "errors": []}


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(message)
	print("FLOW_PROBE_ERROR %s" % message)


func _wait_runtime(host: Node, timeout_ms: int = 15000) -> Node:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var runtime_v: Variant = host.get("runtime")
		if runtime_v is Node:
			var runtime := runtime_v as Node
			if bool(runtime.get("ready_done")) or bool(runtime.get("load_failed")):
				return runtime
		await process_frame
	return null


func _run_case(
	contract: ContractData,
	outcome: String,
	reason: String,
	expect_result: String,
	expect_side: String,
	expect_mission: String
) -> void:
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_fail("GameState autoload unavailable")
		return
	for stale in [SAVE_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH, JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(stale):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(stale))
	var save_service = load("res://game/src/app/save_service.gd").new(SAVE_PATH, JOURNAL_PATH)
	gs.set("save_service", save_service)
	gs.set("profile", save_service.default_profile())
	gs.call("load_profile_state")
	gs.call("ensure_starter_roster")
	var merc_dicts: Array = gs.call("roster_dicts") as Array
	if merc_dicts.is_empty():
		_fail("starter roster unavailable")
		return
	var merc_uuid: String = str((merc_dicts[0] as Dictionary).get("uuid", ""))
	gs.set("selected_merc_uuid", merc_uuid)
	gs.set("last_result", "")
	gs.set("last_result_cause", "")
	var funds_before: int = int(gs.call("company_funds"))
	gs.call("start_mission", contract, merc_uuid)
	var expected_seed := int(MissionFlowRules.resolve_contract_config(contract).get("seed", -1))
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
		await process_frame
	var host := (load(SCENE_PATH) as PackedScene).instantiate() as Node
	root.add_child(host)
	current_scene = host
	var runtime := await _wait_runtime(host)
	var rec: Dictionary = {"mission": str(contract.mission_id), "side": str(contract.player_side), "outcome": outcome}
	if runtime == null:
		_fail("%s: runtime did not become ready" % rec["mission"])
		host.queue_free()
		return
	rec["runtime_scene"] = "trench_mission"
	rec["mission_id"] = str(runtime.get("mission_id"))
	rec["player_side"] = str(runtime.get("player_side"))
	rec["seed"] = int(runtime.get("seed_value"))
	rec["seed_matches_contract"] = int(runtime.get("seed_value")) == expected_seed
	rec["flow_mode"] = bool(runtime.get("flow_mode"))
	rec["probe_mode"] = bool(runtime.get("probe_mode"))
	rec["briefing_enabled"] = not bool(runtime.get("_no_briefing"))
	rec["load_failed"] = bool(runtime.get("load_failed"))
	rec["host_pause_ready"] = bool(host.get("_ready_done"))
	rec["runtime_ready"] = bool(runtime.get("ready_done"))
	if str(runtime.get("mission_id")) != expect_mission:
		_fail("%s/%s: runtime mission mismatch %s" % [rec["mission"], rec["side"], str(runtime.get("mission_id"))])
	if str(runtime.get("player_side")) != expect_side:
		_fail("%s/%s: runtime side mismatch %s" % [rec["mission"], rec["side"], str(runtime.get("player_side"))])
	if not bool(rec["flow_mode"]) or bool(rec["probe_mode"]) or not bool(rec["briefing_enabled"]):
		_fail("%s/%s: flow configuration wrong" % [rec["mission"], rec["side"]])
	if int(runtime.get("seed_value")) != expected_seed:
		_fail("%s/%s: seed mismatch" % [rec["mission"], rec["side"]])
	rec["not_finished_at_start"] = not bool(runtime.get("mission_finished"))
	if outcome == "victory":
		# Drive the real runtime sector state to the relief phase, prove the
		# mission does NOT complete there, then reach the rear extraction point
		# and let the real runtime result path hand off to Results.
		_drive_state_to_relief(runtime)
		rec["state_phase_before_extraction"] = str((runtime.get("state") as RefCounted).call("phase"))
		rec["extraction_ready_before"] = bool((runtime.get("state") as RefCounted).call("extraction_ready"))
		rec["not_finished_before_extraction"] = not bool(runtime.get("mission_finished"))
		var ex_state: Dictionary = runtime.call("get_extraction_state") as Dictionary
		rec["extraction_distance_before"] = snappedf(float(ex_state.get("distance", -1.0)), 0.1)
		if str(rec["state_phase_before_extraction"]) != "relief" or not bool(rec["extraction_ready_before"]):
			_fail("%s/%s: runtime did not reach relief before extraction" % [rec["mission"], rec["side"]])
		if bool(runtime.get("mission_finished")):
			_fail("%s/%s: mission finished before extraction" % [rec["mission"], rec["side"]])
		var player: Node3D = runtime.get("player") as Node3D
		player.call("teleport_to", ex_state["pos"] as Vector3, 0.0)
		var steps: int = 0
		while steps < 10 and not bool(runtime.get("mission_finished")):
			runtime.call("advance", 1.0 / 60.0)
			steps += 1
		rec["extraction_advance_steps"] = steps
		rec["finished_after_extraction"] = bool(runtime.get("mission_finished"))
		if not bool(rec["finished_after_extraction"]):
			_fail("%s/%s: mission did not finish at extraction" % [rec["mission"], rec["side"]])
	else:
		# Loss path result (suppressed mission result panel in flow mode).
		runtime.call("_finish_mission", outcome, reason)
	await process_frame
	await process_frame
	await process_frame
	rec["mission_result"] = str(gs.get("last_result"))
	rec["mission_cause"] = str(gs.get("last_result_cause"))
	rec["roster_size"] = (gs.call("roster_dicts") as Array).size()
	var funds_after: int = int(gs.call("company_funds"))
	rec["funds_before"] = funds_before
	rec["funds_after"] = funds_after
	rec["result_panel_suppressed"] = not bool(runtime.get("_result_panel_shown")) if is_instance_valid(runtime) else true
	rec["current_scene"] = str(current_scene.name) if current_scene != null else ""
	rec["ready"] = true
	if str(gs.get("last_result")) != expect_result:
		_fail("%s/%s: result %s != %s" % [rec["mission"], rec["side"], str(gs.get("last_result")), expect_result])
	if str(gs.get("last_result_cause")) != reason:
		_fail("%s/%s: cause %s != %s" % [rec["mission"], rec["side"], str(gs.get("last_result_cause")), reason])
	if outcome == "victory":
		if funds_after <= funds_before or int(rec["roster_size"]) < 1:
			_fail("%s/%s: victory rewards missing" % [rec["mission"], rec["side"]])
		if not bool(rec.get("not_finished_before_extraction", false)) or not bool(rec.get("finished_after_extraction", false)):
			_fail("%s/%s: victory must require extraction" % [rec["mission"], rec["side"]])
		if str(rec.get("state_phase_before_extraction", "")) != "relief":
			_fail("%s/%s: victory flow did not pass through relief/extraction" % [rec["mission"], rec["side"]])
	else:
		if int(rec["roster_size"]) != 0:
			_fail("%s/%s: failure permadeath/roster wrong" % [rec["mission"], rec["side"]])
	if str(rec["current_scene"]) != "Results":
		_fail("%s/%s: results handoff failed (scene=%s)" % [rec["mission"], rec["side"], str(rec["current_scene"])])
	(_report["cases"] as Array).append(rec)
	print("FLOW_PROBE_CASE %s/%s result=%s cause=%s scene=%s" % [
		rec["mission"], rec["side"], rec["mission_result"], rec["mission_cause"], rec["current_scene"],
	])


func _drive_state_to_relief(runtime: Node) -> void:
	var state: RefCounted = runtime.get("state") as RefCounted
	var kind: String = str(runtime.get("mission_kind"))
	if kind == "assault":
		state.call("step", 50.0)
		state.call("step", float(state.call("barrage_lift_time_seconds")) + 0.05)
	else:
		state.call("step", 60.0)
		state.call("step", 180.0)
		state.call("step", 90.0)
	var objectives: Array = state.get("objectives") as Array
	if kind == "assault":
		for obj_v in objectives:
			var obj: Dictionary = obj_v as Dictionary
			if str(obj["kind"]) == "bomb_dugout":
				state.call("begin_dugout_charge", str(obj["target_id"]))
				state.call("step", 3.05)
				state.call("step", 3.05)
			else:
				var res: Dictionary = state.call("begin_node_action", str(obj["target_id"]))
				if bool(res.get("ok", false)):
					state.call("step", float(res.get("duration", 0.0)) + 0.05)
		state.call("step", 0.0)
	# Advance through counterattack waves into relief.
	var guard: int = 0
	while str(state.call("phase")) != "relief" and guard < 40:
		state.call("step", 20.0)
		guard += 1


func _run() -> void:
	await process_frame
	await _run_case(
		ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german_empire"),
		"victory", "relief_handover", "completed", "german_empire", "ww1_over_the_top"
	)
	await _run_case(
		ContractData.new("ww1_stand_to", "ww1", false, "ww1_stand_to", "british_commonwealth"),
		"loss", "line_breached", "all_dead", "british_commonwealth", "ww1_stand_to"
	)
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH, JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("FLOW_PROBE_DONE ok=%s cases=%d errors=%d" % [
		str(_report["ok"]), (_report["cases"] as Array).size(), (_report["errors"] as Array).size(),
	])
	quit(0 if bool(_report["ok"]) else 1)
