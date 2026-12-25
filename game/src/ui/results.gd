extends Control

## Mission results screen.

var _status: Label


func _ready() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.09, 1)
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
	title.text = "RESULTS"
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	var back := Button.new()
	back.text = "Return to Hub"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	vbox.add_child(back)

	var lines: Array[String] = []
	if GameState.active_contract != null:
		var mission_name := _mission_name_for_contract(GameState.active_contract.id)
		lines.append("Contract: %s (%s)" % [GameState.active_contract.id, mission_name])
		lines.append("Era: %s | Hard: %s" % [GameState.active_contract.era, str(GameState.active_contract.is_hard)])
	lines.append("Result: %s" % GameState.last_result)
	if GameState.last_result == "all_dead":
		lines.append("All mercenaries were lost. Recruit a replacement.")
	elif GameState.last_result == "aborted":
		lines.append("Mission aborted. No rewards gained.")
	elif GameState.last_result == "completed":
		lines.append("Mission completed. Survivors gained XP.")
	elif GameState.last_result == "partial":
		lines.append("Partial extraction. Survivors gained XP.")
	lines.append("")
	lines.append("Surviving roster:")
	if GameState.roster.is_empty():
		lines.append("- (none)")
	for merc in GameState.roster:
		lines.append("- %s [%s] lvl %d xp %d (%s)" % [merc.merc_uuid, merc.class_type, merc.level, merc.xp, merc.state])
	_status.text = "\n".join(lines)


func _mission_name_for_contract(contract_id: String) -> String:
	var content := ContentService.new()
	var era := "wwii"
	if GameState.active_contract != null and str(GameState.active_contract.id) == contract_id:
		era = str(GameState.active_contract.era)
	var mission: Dictionary = content.pick_mission_for_era(era)
	if mission.is_empty():
		return "Mission"
	return str(mission.get("name", "Mission"))
