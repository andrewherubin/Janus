extends Control

## Mission results screen.

var _status: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.07, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.12, 0.95)
	style.border_color = Color(0.45, 0.48, 0.36, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.name = "Title"
	title.text = "RESULTS"
	title.add_theme_font_size_override("font_size", 40)
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	var back := Button.new()
	back.text = "Return to Hub"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	vbox.add_child(back)

	var armory := Button.new()
	armory.text = "Deploy Again (Armory)"
	armory.disabled = GameState.roster.is_empty()
	armory.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	vbox.add_child(armory)

	var has_net := multiplayer.multiplayer_peer != null and SessionNet.players.size() > 0
	if has_net:
		var lobby := Button.new()
		lobby.text = "Return to Lobby"
		lobby.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
		vbox.add_child(lobby)

	var lines: Array[String] = []
	var result := str(GameState.last_result)
	var title_node := title
	if GameState.active_contract != null:
		var mission_name := _mission_name_for_contract(GameState.active_contract.id)
		lines.append("Contract: %s (%s)" % [GameState.active_contract.id, mission_name])
		lines.append("Era: %s | Hard: %s" % [GameState.active_contract.era, str(GameState.active_contract.is_hard)])
	lines.append("")
	match result:
		"completed":
			if title_node != null:
				title_node.text = "MISSION COMPLETE"
				title_node.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5, 1))
			lines.append("Result: COMPLETED")
			lines.append("All objectives completed. Team extracted. Survivors gained XP.")
		"partial":
			if title_node != null:
				title_node.text = "PARTIAL EXTRACTION"
				title_node.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35, 1))
			lines.append("Result: PARTIAL")
			lines.append("Some mercs extracted. Survivors gained XP.")
		"aborted":
			if title_node != null:
				title_node.text = "MISSION ABORTED"
				title_node.add_theme_color_override("font_color", Color(0.95, 0.7, 0.3, 1))
			lines.append("Result: ABORTED")
			lines.append("Mission aborted. No rewards gained.")
		"all_dead":
			if title_node != null:
				title_node.text = "KIA - MISSION FAILED"
				title_node.add_theme_color_override("font_color", Color(0.95, 0.35, 0.3, 1))
			lines.append("Result: ALL DEAD")
			lines.append("All mercenaries were lost. Recruit a replacement before deploying.")
		_:
			lines.append("Result: %s" % result)
	lines.append("")
	lines.append("Roster:")
	if GameState.roster.is_empty():
		lines.append("- (none) - recruit from Hub")
	for merc in GameState.roster:
		var active_tag := " (active)" if merc.merc_uuid == GameState.selected_merc_uuid else ""
		lines.append("- %s%s | %s | lvl %d xp %d | %s" % [
			merc.display_name(),
			active_tag,
			IdentityRules.role_title(merc.class_type),
			merc.level,
			merc.xp,
			merc.state,
		])
	lines.append("")
	if GameState.roster.is_empty():
		lines.append("Next: Return to Hub and recruit a replacement mercenary.")
	elif result == "completed" or result == "partial":
		lines.append("Next: Return to Hub/Armory to deploy another contract.")
	else:
		lines.append("Next: Return to Hub, check roster, then redeploy when ready.")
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


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
