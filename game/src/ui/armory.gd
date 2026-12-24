extends Control

## Armory/contract selection screen.

var _status: Label
var _contracts: Array[ContractData] = []
var _buttons_box: VBoxContainer


func _ready() -> void:
	_build_ui()
	_refresh_contracts()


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

	var title := Label.new()
	title.text = "ARMORY / CONTRACTS"
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_buttons_box)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh Contracts"
	refresh_btn.pressed.connect(_refresh_contracts)
	vbox.add_child(refresh_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	vbox.add_child(back_btn)


func _refresh_contracts() -> void:
	_contracts = GameState.new_contracts()
	var lines: Array[String] = []
	lines.append("Select a contract to deploy:")
	for i in range(_contracts.size()):
		var c := _contracts[i]
		lines.append("%d) %s (era: %s) - reward x%.2f" % [i + 1, c.id, c.era, c.reward_multiplier])
	_status.text = "\n".join(lines)

	for child in _buttons_box.get_children():
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var btn := Button.new()
		btn.text = "Deploy %s" % c.id
		btn.pressed.connect(func(contract: ContractData = c) -> void: _deploy(contract))
		_buttons_box.add_child(btn)


func _deploy(contract: ContractData) -> void:
	GameState.ensure_roster()
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")
