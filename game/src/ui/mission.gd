extends Control

## Mission screen: simple objective-resolution loop (playable slice).

var _status: Label


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.08, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "MISSION"
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	for i in range(3):
		var btn := Button.new()
		btn.text = "Complete Objective %d" % (i + 1)
		var obj_id := i
		btn.pressed.connect(func(idx: int = obj_id): _complete(idx))
		vbox.add_child(btn)

	var extract_btn := Button.new()
	extract_btn.text = "Extract"
	extract_btn.pressed.connect(_extract)
	vbox.add_child(extract_btn)

	var abort_btn := Button.new()
	abort_btn.text = "Abort Mission"
	abort_btn.pressed.connect(_abort)
	vbox.add_child(abort_btn)


func _refresh() -> void:
	var lines: Array[String] = []
	var contract_id := GameState.active_contract.id if GameState.active_contract != null else "(none)"
	lines.append("Contract: %s" % contract_id)
	lines.append("")
	for obj in GameState.objectives:
		var done := "done" if obj.is_completed() else "pending"
		lines.append("[%s] %s - %s" % [done, obj.id, obj.description])
	lines.append("")
	lines.append("Extraction available: %s" % str(GameState.can_extract()))
	_status.text = "\n".join(lines)


func _complete(index: int) -> void:
	if index < 0 or index >= GameState.objectives.size():
		return
	var obj := GameState.objectives[index]
	var ok := GameState.complete_objective(obj.id)
	if not ok:
		_status.text += "\nCould not complete %s (follow sequence)." % obj.id
	else:
		_refresh()


func _extract() -> void:
	GameState.extract_all()
	get_tree().change_scene_to_file("res://game/src/ui/results.tscn")


func _abort() -> void:
	for merc in GameState.roster:
		if merc.state != "dead":
			merc.state = "active"
	GameState.last_result = MissionRules.handle_unresolved_contract()
	GameState.mission_started = false
	get_tree().change_scene_to_file("res://game/src/ui/results.tscn")
