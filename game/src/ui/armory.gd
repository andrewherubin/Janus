extends Control

## Armory/contract selection screen with mercenary identity, portrait and loadout flow.

var _status: Label
var _loadout_label: Label
var _loadout_feedback: Label
var _contract_detail: Label
var _next_step: Label
var _contracts: Array[ContractData] = []
var _buttons_box: VBoxContainer
var _roster_box: VBoxContainer
var _portrait: MercenaryPortrait
var _selected_merc_index: int = 0
var _selected_contract_index: int = -1
var _content := ContentService.new()


func _ready() -> void:
	_build_ui()
	_refresh_all()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.12, 0.95)
	style.border_color = Color(0.45, 0.48, 0.36, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(14)
	return style


func _inner_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.11, 0.09, 0.95)
	style.border_color = Color(0.34, 0.37, 0.28, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(10)
	return style


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.07, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var title := Label.new()
	title.text = "ARMORY / DEPLOY"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	root.add_child(title)

	_next_step = Label.new()
	_next_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_step.add_theme_color_override("font_color", Color(0.95, 0.90, 0.62, 1))
	root.add_child(_next_step)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)

	# Left: loadout / roster
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_stylebox_override("panel", _panel_style())
	body.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)

	var loadout_title := Label.new()
	loadout_title.text = "MERC / LOADOUT"
	loadout_title.add_theme_font_size_override("font_size", 22)
	loadout_title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	lv.add_child(loadout_title)

	var identity_panel := PanelContainer.new()
	identity_panel.name = "LoadoutIdentityPanel"
	identity_panel.add_theme_stylebox_override("panel", _inner_panel_style())
	lv.add_child(identity_panel)

	var identity_row := HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 12)
	identity_panel.add_child(identity_row)

	_portrait = MercenaryPortrait.new()
	_portrait.name = "PortraitPreview"
	_portrait.custom_minimum_size = Vector2(112, 112)
	identity_row.add_child(_portrait)

	_loadout_label = Label.new()
	_loadout_label.name = "LoadoutLabel"
	_loadout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_loadout_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_row.add_child(_loadout_label)

	_roster_box = VBoxContainer.new()
	_roster_box.name = "RosterBox"
	_roster_box.add_theme_constant_override("separation", 6)
	lv.add_child(_roster_box)

	var equip_btn := Button.new()
	equip_btn.text = "Equip Class Weapon"
	equip_btn.pressed.connect(_equip_selected)
	lv.add_child(equip_btn)

	var unequip_btn := Button.new()
	unequip_btn.text = "Unequip All"
	unequip_btn.pressed.connect(_unequip_selected)
	lv.add_child(unequip_btn)

	_loadout_feedback = Label.new()
	_loadout_feedback.name = "LoadoutFeedback"
	_loadout_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_loadout_feedback.add_theme_color_override("font_color", Color(0.78, 0.86, 0.74, 1))
	lv.add_child(_loadout_feedback)

	# Right: contracts
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", _panel_style())
	body.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)

	var contracts_title := Label.new()
	contracts_title.text = "CONTRACTS"
	contracts_title.add_theme_font_size_override("font_size", 22)
	contracts_title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	rv.add_child(contracts_title)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_status)

	_contract_detail = Label.new()
	_contract_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contract_detail.add_theme_color_override("font_color", Color(0.90, 0.90, 0.84, 1))
	_contract_detail.text = "Select a contract to see mission setting and objectives."
	rv.add_child(_contract_detail)

	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 8)
	rv.add_child(_buttons_box)

	var deploy_btn := Button.new()
	deploy_btn.name = "DeployButton"
	deploy_btn.text = "DEPLOY SELECTED CONTRACT"
	deploy_btn.pressed.connect(_deploy_selected)
	rv.add_child(deploy_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh Contracts"
	refresh_btn.pressed.connect(_refresh_contracts)
	rv.add_child(refresh_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	rv.add_child(back_btn)


func _refresh_all() -> void:
	_refresh_roster()
	_refresh_contracts()
	_update_contract_detail()
	_update_next_step()


func _sync_selected_index() -> void:
	if GameState.roster.is_empty():
		_selected_merc_index = 0
		return
	for i in range(GameState.roster.size()):
		if GameState.roster[i].merc_uuid == GameState.selected_merc_uuid:
			_selected_merc_index = i
			return
	_selected_merc_index = clampi(_selected_merc_index, 0, GameState.roster.size() - 1)


func _selected_merc() -> MercenaryData:
	if GameState.roster.is_empty():
		return null
	_sync_selected_index()
	return GameState.roster[_selected_merc_index]


func _update_next_step() -> void:
	var deploy_btn := find_child("DeployButton", true, false) as Button
	if GameState.roster.is_empty():
		_next_step.text = "Next step: Recruit a mercenary in Hub before deploying."
		if deploy_btn != null:
			deploy_btn.disabled = true
			deploy_btn.text = "DEPLOY (Recruit a merc first)"
	elif _selected_contract_index < 0:
		_next_step.text = "Next step: Select a contract on the right, then press DEPLOY."
		if deploy_btn != null:
			deploy_btn.disabled = true
			deploy_btn.text = "DEPLOY (Select a contract)"
	else:
		_next_step.text = "Ready: Check the active mercenary and contract details, then press DEPLOY SELECTED CONTRACT."
		if deploy_btn != null:
			deploy_btn.disabled = false
			deploy_btn.text = "DEPLOY SELECTED CONTRACT"


func _refresh_roster() -> void:
	_sync_selected_index()
	if _selected_merc_index >= GameState.roster.size():
		_selected_merc_index = max(0, GameState.roster.size() - 1)
	for child in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	for i in range(GameState.roster.size()):
		var merc: MercenaryData = GameState.roster[i]
		var btn := Button.new()
		btn.name = "MercRow_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix := ">" if i == _selected_merc_index else " "
		btn.text = "%s %s | %s | Lv %d | HP %d/%d" % [
			prefix,
			merc.display_name(),
			merc.class_type.capitalize(),
			merc.level,
			merc.health,
			merc.max_health,
		]
		var idx := i
		btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_merc(selected_idx))
		_roster_box.add_child(btn)
	_update_loadout_label()
	_update_contract_detail()
	_update_next_step()


func _update_loadout_label() -> void:
	if GameState.roster.is_empty():
		_portrait.visible = false
		_portrait.set_merc(null)
		_loadout_label.text = "No mercenaries available. Go to Hub and recruit first."
		return
	var merc: MercenaryData = GameState.roster[_selected_merc_index]
	_portrait.visible = true
	_portrait.set_merc(merc)
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_name := str(weapon.get("name", "Unknown"))
	var weapon_id := str(weapon.get("id", ""))
	var equipped_names: Array[String] = []
	for item_id in merc.equipment:
		equipped_names.append(_content.get_weapon_name(str(item_id)))
	var equipped_text := ", ".join(equipped_names) if not equipped_names.is_empty() else "(class default)"
	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	_loadout_label.text = "%s\n%s | %s | Lv %d\nXP %d (%d / %d to next) | HP %d/%d\nOrigin: %s\n%s\nLook: %s\nWeapon in mission: %s (%s)\nEquipped: %s" % [
		merc.display_name(),
		IdentityRules.role_title(merc.class_type),
		merc.rarity.capitalize(),
		merc.level,
		merc.xp,
		into,
		needed,
		merc.health,
		merc.max_health,
		IdentityRules.origin_label(merc.origin),
		merc.background,
		IdentityRules.appearance_summary(merc),
		weapon_name,
		weapon_id,
		equipped_text,
	]


func _select_merc(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	_selected_merc_index = index
	GameState.select_merc(GameState.roster[index].merc_uuid)
	_loadout_feedback.text = "Active mercenary set to %s." % GameState.roster[index].display_name()
	_refresh_roster()


func _equip_selected() -> void:
	var merc := _selected_merc()
	if merc == null:
		return
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_id := str(weapon.get("id", ""))
	if weapon_id == "":
		_loadout_feedback.text = "No class weapon found for %s." % merc.class_type
		return
	if merc.equipment.has(weapon_id):
		_loadout_feedback.text = "%s already equipped." % _content.get_weapon_name(weapon_id)
		return
	if not merc.equip(weapon_id):
		_loadout_feedback.text = "Cannot equip %s (capacity/eligibility)." % _content.get_weapon_name(weapon_id)
		return
	GameState.save()
	_loadout_feedback.text = "Equipped %s for %s." % [_content.get_weapon_name(weapon_id), merc.display_name()]
	_refresh_roster()


func _unequip_selected() -> void:
	var merc := _selected_merc()
	if merc == null:
		return
	merc.equipment.clear()
	GameState.save()
	_loadout_feedback.text = "Unequipped all gear for %s." % merc.display_name()
	_refresh_roster()


func _refresh_contracts() -> void:
	_contracts = GameState.new_contracts()
	_selected_contract_index = -1
	_update_contract_status()
	_rebuild_contract_buttons()
	# Auto-select first contract for clarity.
	if not _contracts.is_empty():
		_select_contract(0)
	else:
		_update_next_step()


func _update_contract_status() -> void:
	var lines: Array[String] = []
	lines.append("Select a contract (details shown below):")
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var selected := (i == _selected_contract_index)
		var prefix := ">" if selected else " "
		if c.difficulty_hidden or c.reward_hidden:
			lines.append("%s %d) %s (%s) - Difficulty: ??? Reward: ???" % [prefix, i + 1, c.id, c.era.to_upper()])
		else:
			var risk := "HARD" if c.is_hard else "STANDARD"
			lines.append("%s %d) %s (%s) - %s x%.2f" % [prefix, i + 1, c.id, c.era.to_upper(), risk, c.reward_multiplier])
	_status.text = "\n".join(lines)


func _rebuild_contract_buttons() -> void:
	for child in _buttons_box.get_children():
		_buttons_box.remove_child(child)
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var btn := Button.new()
		btn.text = "Select %s (%s)" % [c.id, c.era.to_upper()]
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
	_update_next_step()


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
	var merc := _selected_merc()
	if merc != null:
		var weapon := _content.get_weapon_for_class(merc.class_type)
		weapon_line = "Active merc: %s | %s | Weapon in mission: %s" % [
			merc.display_name(),
			IdentityRules.role_title(merc.class_type),
			str(weapon.get("name", "Unknown")),
		]
	_contract_detail.text = "Mission: %s (%s)\nSetting: %s\nRisk: %s | Reward x%.2f\nObjectives: 1) Secure area  2) Eliminate hostiles  3) Extract\n%s" % [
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
