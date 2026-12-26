extends Control

## Armory/contract selection screen.

var _status: Label
var _loadout_label: Label
var _contract_detail: Label
var _contracts: Array[ContractData] = []
var _buttons_box: VBoxContainer
var _roster_box: VBoxContainer
var _selected_merc_index: int = 0
var _selected_contract_index: int = -1
var _content := ContentService.new()


func _ready() -> void:
	_build_ui()
	_refresh_all()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.09, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "ARMORY / CONTRACTS"
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	var loadout_title := Label.new()
	loadout_title.text = "Loadout"
	loadout_title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(loadout_title)

	_loadout_label = Label.new()
	_loadout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_loadout_label)

	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_roster_box)

	var equip_btn := Button.new()
	equip_btn.text = "Equip Class Weapon"
	equip_btn.pressed.connect(_equip_selected)
	vbox.add_child(equip_btn)

	var unequip_btn := Button.new()
	unequip_btn.text = "Unequip All"
	unequip_btn.pressed.connect(_unequip_selected)
	vbox.add_child(unequip_btn)

	var contracts_title := Label.new()
	contracts_title.text = "Contracts"
	contracts_title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(contracts_title)

	_contract_detail = Label.new()
	_contract_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contract_detail.add_theme_color_override("font_color", Color(0.84, 0.84, 0.80, 1))
	_contract_detail.text = "Select a contract to see mission setting and objectives."
	vbox.add_child(_contract_detail)

	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_buttons_box)

	var deploy_btn := Button.new()
	deploy_btn.text = "Deploy Selected Contract"
	deploy_btn.pressed.connect(_deploy_selected)
	vbox.add_child(deploy_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh Contracts"
	refresh_btn.pressed.connect(_refresh_contracts)
	vbox.add_child(refresh_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	vbox.add_child(back_btn)


func _refresh_all() -> void:
	_refresh_roster()
	_refresh_contracts()
	_update_contract_detail()


func _refresh_roster() -> void:
	if _selected_merc_index >= GameState.roster.size():
		_selected_merc_index = max(0, GameState.roster.size() - 1)
	for child in _roster_box.get_children():
		child.queue_free()
	for i in range(GameState.roster.size()):
		var merc: MercenaryData = GameState.roster[i]
		var btn := Button.new()
		var prefix := ">" if i == _selected_merc_index else " "
		btn.text = "%s %s [%s] hp %d/%d gear:%d/%d" % [
			prefix,
			merc.merc_uuid,
			merc.class_type,
			merc.health,
			merc.max_health,
			merc.equipment.size(),
			RosterRules.get_class_capacity(merc.class_type),
		]
		var idx := i
		btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_merc(selected_idx))
		_roster_box.add_child(btn)
	_update_loadout_label()
	_update_contract_detail()


func _update_loadout_label() -> void:
	if GameState.roster.is_empty():
		_loadout_label.text = "No mercenaries available."
		return
	var merc: MercenaryData = GameState.roster[_selected_merc_index]
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_name := str(weapon.get("name", "Unknown"))
	var weapon_id := str(weapon.get("id", ""))
	var equipped_names: Array[String] = []
	for item_id in merc.equipment:
		equipped_names.append(_content.get_weapon_name(str(item_id)))
	var equipped_text := ", ".join(equipped_names) if not equipped_names.is_empty() else "(none)"
	_loadout_label.text = "Selected: %s [%s]\nClass weapon: %s (%s)\nEquipped: %s" % [
		merc.merc_uuid,
		merc.class_type,
		weapon_name,
		weapon_id,
		equipped_text,
	]


func _select_merc(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	_selected_merc_index = index
	_refresh_roster()


func _equip_selected() -> void:
	if GameState.roster.is_empty():
		return
	var merc: MercenaryData = GameState.roster[_selected_merc_index]
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_id := str(weapon.get("id", ""))
	if weapon_id == "":
		_status.text = "No class weapon found for %s." % merc.class_type
		return
	if merc.equipment.has(weapon_id):
		_status.text = "%s already equipped." % _content.get_weapon_name(weapon_id)
		return
	if not merc.equip(weapon_id):
		_status.text = "Cannot equip %s (capacity/eligibility)." % _content.get_weapon_name(weapon_id)
		return
	GameState.save()
	_status.text = "Equipped %s for %s." % [_content.get_weapon_name(weapon_id), merc.merc_uuid]
	_refresh_roster()


func _unequip_selected() -> void:
	if GameState.roster.is_empty():
		return
	var merc: MercenaryData = GameState.roster[_selected_merc_index]
	merc.equipment.clear()
	GameState.save()
	_status.text = "Unequipped all gear for %s." % merc.merc_uuid
	_refresh_roster()


func _refresh_contracts() -> void:
	_contracts = GameState.new_contracts()
	_selected_contract_index = -1
	_update_contract_status()
	_rebuild_contract_buttons()


func _update_contract_status() -> void:
	var lines: Array[String] = []
	lines.append("Select a contract to reveal details, then deploy:")
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var selected := (i == _selected_contract_index)
		var prefix := ">" if selected else " "
		if c.difficulty_hidden or c.reward_hidden:
			lines.append("%s %d) %s (era: %s) - Difficulty: ??? Reward: ???" % [prefix, i + 1, c.id, c.era])
		else:
			var risk := "HARD" if c.is_hard else "STANDARD"
			lines.append("%s %d) %s (era: %s) - %s reward x%.2f" % [prefix, i + 1, c.id, c.era, risk, c.reward_multiplier])
	_status.text = "\n".join(lines)


func _rebuild_contract_buttons() -> void:
	for child in _buttons_box.get_children():
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var btn := Button.new()
		btn.text = "Select/Reveal %s" % c.id
		var idx := i
		btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_contract(selected_idx))
		_buttons_box.add_child(btn)


func _select_contract(index: int) -> void:
	if index < 0 or index >= _contracts.size():
		return
	_selected_contract_index = index
	_contracts[index].reveal()
	GameState.active_contract = _contracts[index]
	_update_contract_status()
	_update_contract_detail()


func _update_contract_detail() -> void:
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_contract_detail.text = "Select a contract to see mission setting and objectives."
		return
	var c := _contracts[_selected_contract_index]
	var mission := _content.pick_mission_for_era(c.era)
	var mission_name := str(mission.get("name", "Mission"))
	var era_name := c.era.to_upper()
	var setting := "WWII European theatre (forest/outpost zone)"
	if c.era == "cold_war":
		setting = "Cold War conflict zone"
	elif c.era == "modern":
		setting = "Modern conflict zone"
	var weapon_line := "No merc selected."
	if not GameState.roster.is_empty() and _selected_merc_index < GameState.roster.size():
		var merc: MercenaryData = GameState.roster[_selected_merc_index]
		var weapon := _content.get_weapon_for_class(merc.class_type)
		weapon_line = "Active merc: %s [%s] | Weapon in mission: %s" % [merc.merc_uuid, merc.class_type.capitalize(), str(weapon.get("name", "Unknown"))]
	_contract_detail.text = "Mission: %s (%s)\nSetting: %s\nRisk: %s | Reward x%.2f\nObjectives: secure area, eliminate hostiles, extract\n%s" % [
		mission_name,
		era_name,
		setting,
		"HARD" if c.is_hard else "STANDARD",
		c.reward_multiplier,
		weapon_line,
	]


func _deploy_selected() -> void:
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_status.text += "\nSelect a contract first."
		return
	var contract := _contracts[_selected_contract_index]
	contract.reveal()
	if GameState.roster.is_empty():
		_status.text += "\nRecruit a mercenary before deploying."
		return
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")
