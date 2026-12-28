extends Node3D

## Generic mission flow host. Resolves the active era/contract/mission runtime
## from data (EraRegistry/era_profiles.json runtime maps + mission data),
## instantiates the configured runtime scene, passes generic runtime options
## before _ready, owns the pause/resume/abort guard, applies the normalized
## result to GameState and hands off to the results screen. No era or mission
## ids are hardcoded here.

signal mission_ready
signal mission_ended(plan: Dictionary)

const RESULTS_SCENE := "res://game/src/ui/results.tscn"
const COMMAND_SCENE := "res://game/src/ui/hub.tscn"

var handoff_enabled: bool = true
var runtime: Node = null
var last_plan: Dictionary = {}

var _contract: ContractData = null
var _mission_def: Dictionary = {}
var _options: Dictionary = {}
var _era: String = ""
var _ready_done: bool = false
var _result_handled: bool = false
var _pause_active: bool = false
var _pending_scene: String = ""
var _saved_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _pause_layer: CanvasLayer = null
var _pause_panel: PanelContainer = null
var _pause_title: Label = null
var _pause_body: Label = null
var _pause_abort_note: Label = null
var _resume_btn: Button = null
var _abort_btn: Button = null
var _error_layer: CanvasLayer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bootstrap_flow()


func _bootstrap_flow() -> void:
	_contract = GameState.active_contract
	if _contract == null:
		_contract = MissionFlowRules.fallback_contract()
		GameState.active_contract = _contract
	if not GameState.mission_started:
		GameState.start_mission(_contract)
	_era = str(_contract.era)
	if _era.strip_edges() == "":
		_era = EraContext.default_era_id()
	var content := ContentService.new()
	_mission_def = content.get_mission_for_contract(
		str(_contract.mission_id), str(_contract.id), _era, str(_contract.player_side)
	)
	var deploy_snapshot: Dictionary = GameState.deploy_snapshot_for_contract(_contract)
	_options = MissionFlowRules.runtime_options_for_contract(_contract, _mission_def, deploy_snapshot)
	_build_pause_ui()
	var runtime_scene := str(_options.get("runtime_scene", "")).strip_edges()
	if runtime_scene == "" or not ResourceLoader.exists(runtime_scene):
		_show_runtime_error("Mission runtime scene is unavailable: %s" % runtime_scene)
		return
	var packed := load(runtime_scene) as PackedScene
	if packed == null:
		_show_runtime_error("Mission runtime scene could not be loaded: %s" % runtime_scene)
		return
	var instance := packed.instantiate()
	if instance == null:
		_show_runtime_error("Mission runtime scene could not be instantiated: %s" % runtime_scene)
		return
	runtime = instance
	configure_runtime_node(runtime, _options)
	if runtime.has_signal("mission_ready"):
		runtime.connect("mission_ready", Callable(self, "_on_runtime_ready"))
	if runtime.has_signal("mission_ended"):
		runtime.connect("mission_ended", Callable(self, "_on_runtime_ended"))
	add_child(runtime)
	runtime.process_mode = Node.PROCESS_MODE_PAUSABLE


func configure_runtime_node(node: Node, options: Dictionary) -> void:
	if node == null:
		return
	if node.has_method("configure_runtime"):
		node.call("configure_runtime", options)
		return
	var property_names: Dictionary = {}
	for property_info in node.get_property_list():
		if typeof(property_info) == TYPE_DICTIONARY:
			property_names[str(property_info.get("name", ""))] = true
	for key in options.keys():
		if property_names.has(str(key)):
			node.set(str(key), options[key])


func _on_runtime_ready() -> void:
	_ready_done = true
	mission_ready.emit()


func _on_runtime_ended(result: Dictionary) -> void:
	if _result_handled:
		return
	_result_handled = true
	if _pause_active:
		_leave_pause_state()
	last_plan = apply_result(result)
	mission_ended.emit(last_plan)
	if handoff_enabled:
		_queue_scene(RESULTS_SCENE)


func apply_result(result: Dictionary) -> Dictionary:
	last_plan = MissionFlowRules.apply_result(GameState, result, _mission_def)
	return last_plan


func _queue_scene(path: String) -> void:
	if path == "":
		return
	if not is_inside_tree():
		UITheme.change_scene(self, path)
		return
	_pending_scene = path
	call_deferred("_perform_scene_handoff")


func _perform_scene_handoff() -> void:
	var path := _pending_scene
	_pending_scene = ""
	if path != "":
		UITheme.change_scene(self, path)


func _build_pause_ui() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.layer = 90
	_pause_layer.visible = false
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.name = "PauseDim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.025, 0.022, 0.74)
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.name = "PauseCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	_pause_panel = UITheme.make_panel("hero", 14)
	_pause_panel.name = "PausePanel"
	_pause_panel.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(_pause_panel)
	var column := VBoxContainer.new()
	column.name = "PauseContent"
	column.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(column)
	var accent := EraContext.theme_color(_era, "gold", UITheme.COLOR_GOLD)
	_pause_title = UITheme.make_label(
		EraContext.copy(_era, "pause_title", "PAUSED"), UITheme.FONT_TITLE, accent, true
	)
	_pause_title.name = "PauseTitle"
	column.add_child(_pause_title)
	_pause_body = UITheme.make_label(
		EraContext.copy(_era, "pause_body", "Deployment paused."),
		UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true
	)
	_pause_body.name = "PauseBody"
	_pause_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_pause_body)
	_resume_btn = UITheme.make_button("RESUME", "primary", Vector2(0.0, 38.0))
	_resume_btn.name = "PauseResumeButton"
	_resume_btn.pressed.connect(resume_from_pause)
	column.add_child(_resume_btn)
	_abort_btn = UITheme.make_button("ABORT MISSION", "secondary", Vector2(0.0, 36.0))
	_abort_btn.name = "PauseAbortButton"
	_abort_btn.pressed.connect(abort_to_command)
	column.add_child(_abort_btn)
	_pause_abort_note = UITheme.make_label(
		EraContext.copy(_era, "pause_abort_note", "Abort: no fee or rewards; fallen mercenaries stay lost."),
		UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true
	)
	_pause_abort_note.name = "PauseAbortNote"
	_pause_abort_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_pause_abort_note)


func _show_runtime_error(message: String) -> void:
	_result_handled = true
	_error_layer = CanvasLayer.new()
	_error_layer.name = "RuntimeErrorLayer"
	_error_layer.layer = 95
	add_child(_error_layer)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.032, 0.03, 0.96)
	_error_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_error_layer.add_child(center)
	var panel := UITheme.make_panel("hero", 16)
	panel.custom_minimum_size = Vector2(520.0, 0.0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var title := UITheme.make_label("DEPLOYMENT FAILED", UITheme.FONT_TITLE, UITheme.COLOR_DANGER, true)
	title.name = "RuntimeErrorTitle"
	col.add_child(title)
	var label := UITheme.make_label(message, UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	label.name = "RuntimeErrorLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(label)
	var back := UITheme.make_button("RETURN TO COMMAND", "primary", Vector2(0.0, 38.0))
	back.name = "RuntimeErrorBackButton"
	back.pressed.connect(_on_runtime_error_back)
	col.add_child(back)


func _on_runtime_error_back() -> void:
	if GameState.mission_started:
		GameState.abort_mission("aborted_runtime_unavailable")
	UITheme.change_scene(self, COMMAND_SCENE)


func _input(event: InputEvent) -> void:
	if _result_handled or runtime == null:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _pause_active:
		resume_from_pause()
		get_viewport().set_input_as_handled()
	elif _ready_done:
		pause_game()
		get_viewport().set_input_as_handled()


func pause_game() -> void:
	if _pause_active or _result_handled:
		return
	_pause_active = true
	_saved_mouse_mode = Input.mouse_mode
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _pause_layer != null:
		_pause_layer.visible = true
	if is_inside_tree():
		get_tree().paused = true
	UITheme.request_focus(_resume_btn)


func _leave_pause_state() -> void:
	_pause_active = false
	if _pause_layer != null:
		_pause_layer.visible = false
	if is_inside_tree():
		get_tree().paused = false


func resume_from_pause() -> void:
	if not _pause_active:
		return
	_leave_pause_state()
	if DisplayServer.get_name() != "headless" and _saved_mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func abort_to_command() -> void:
	if _result_handled:
		return
	_result_handled = true
	if _pause_active:
		_leave_pause_state()
	if GameState.mission_started:
		GameState.abort_mission("aborted_pause")
	last_plan = {
		"victory": false,
		"outcome": "failure",
		"reason": "aborted_pause",
		"era": _era,
		"result": str(GameState.last_result),
		"cause": str(GameState.last_result_cause),
	}
	if handoff_enabled:
		_queue_scene(RESULTS_SCENE)


func _exit_tree() -> void:
	if _pause_active and is_inside_tree():
		get_tree().paused = false
		_pause_active = false
