extends Control

## Hub screen: roster overview and entry to armory.

var _status: Label


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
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

	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.custom_minimum_size = Vector2(96, 96)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vbox.add_child(logo)

	var title := Label.new()
	title.text = "JANUS - HUB"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.86, 0.78, 0.56, 1))
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	var recruit_btn := Button.new()
	recruit_btn.text = "Recruit Mercenary"
	recruit_btn.pressed.connect(_on_recruit)
	vbox.add_child(recruit_btn)

	var armory_btn := Button.new()
	armory_btn.text = "Go to Armory"
	armory_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	vbox.add_child(armory_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "Multiplayer Lobby"
	lobby_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
	vbox.add_child(lobby_btn)

	var settings_btn := Button.new()
	settings_btn.text = "Settings / Controls"
	settings_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/settings.tscn"))
	vbox.add_child(settings_btn)

	var update_btn := Button.new()
	update_btn.text = "Check / Update Game"
	update_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	vbox.add_child(update_btn)


func _refresh() -> void:
	var lines: Array[String] = []
	lines.append("Mercenaries: %d / 3" % GameState.roster.size())
	for merc in GameState.roster:
		lines.append(
			(
				"- %s [%s] lvl %d hp %d/%d (%s)"
				% [merc.merc_uuid, merc.class_type, merc.level, merc.health, merc.max_health, merc.state]
			)
		)
	if GameState.last_result != "":
		lines.append("")
		lines.append("Last mission result: %s" % GameState.last_result)
	_status.text = "\n".join(lines)


func _on_recruit() -> void:
	var merc := GameState.recruit_merc()
	if merc == null:
		_status.text += "\nRoster full."
		return
	_refresh()
