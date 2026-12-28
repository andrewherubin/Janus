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
	var save_service = load("res://game/src/app/save_service.gd").new(SAVE_PATH, JOURNAL_PATH)
	gs.set("save_service", save_service)
	gs.set("profile", save_service.default_profile())
	var roster: Array = gs.get("roster")
	roster.clear()
	var merc: MercenaryData = RosterRules.recruit_merc(909, 1, "vanguard")
	roster.append(merc)
	gs.set("selected_merc_uuid", merc.merc_uuid)
	gs.set("player_xp", 0)
	gs.set("player_level", 1)
	gs.set("last_result", "")
	gs.set("last_result_cause", "")
	gs.call("start_mission", contract)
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
	# Trigger the real mission result path (suppressed mission result panel in flow mode).
	runtime.call("_finish_mission", outcome, reason)
	await process_frame
	await process_frame
	await process_frame
	rec["mission_result"] = str(gs.get("last_result"))
	rec["mission_cause"] = str(gs.get("last_result_cause"))
	rec["roster_size"] = (gs.get("roster") as Array).size()
	rec["player_xp"] = int(gs.get("player_xp"))
	rec["result_panel_suppressed"] = not bool(runtime.get("_result_panel_shown")) if is_instance_valid(runtime) else true
	rec["current_scene"] = str(current_scene.name) if current_scene != null else ""
	rec["ready"] = true
	if str(gs.get("last_result")) != expect_result:
		_fail("%s/%s: result %s != %s" % [rec["mission"], rec["side"], str(gs.get("last_result")), expect_result])
	if str(gs.get("last_result_cause")) != reason:
		_fail("%s/%s: cause %s != %s" % [rec["mission"], rec["side"], str(gs.get("last_result_cause")), reason])
	if outcome == "victory":
		if int(gs.get("player_xp")) <= 0 or (gs.get("roster") as Array).size() != 1:
			_fail("%s/%s: victory rewards missing" % [rec["mission"], rec["side"]])
	else:
		if (gs.get("roster") as Array).size() != 0 or int(gs.get("player_xp")) != 0:
			_fail("%s/%s: failure permadeath/rewards wrong" % [rec["mission"], rec["side"]])
	if str(rec["current_scene"]) != "Results":
		_fail("%s/%s: results handoff failed (scene=%s)" % [rec["mission"], rec["side"], str(rec["current_scene"])])
	(_report["cases"] as Array).append(rec)
	print("FLOW_PROBE_CASE %s/%s result=%s cause=%s scene=%s" % [
		rec["mission"], rec["side"], rec["mission_result"], rec["mission_cause"], rec["current_scene"],
	])


func _run() -> void:
	await process_frame
	await _run_case(
		ContractData.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german_empire"),
		"victory", "relief_handover", "completed", "german_empire", "ww1_over_the_top"
	)
	await _run_case(
		ContractData.new("ww1_stand_to", "ww1", false, 1.0, "ww1_stand_to", "british_commonwealth"),
		"loss", "line_breached", "all_dead", "british_commonwealth", "ww1_stand_to"
	)
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH, JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("FLOW_PROBE_DONE ok=%s cases=%d errors=%d" % [
		str(_report["ok"]), (_report["cases"] as Array).size(), (_report["errors"] as Array).size(),
	])
	quit(0 if bool(_report["ok"]) else 1)
