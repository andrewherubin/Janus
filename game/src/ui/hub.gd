extends Control

## Hub screen: roster overview and recruitment.

var _status: Label
var _detail: Label
var _next_step: Label
var _selected_class := "vanguard"
var _content := ContentService.new()


func _ready() -> void:
	_build_ui()
	_refresh()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.12, 0.95)
	style.border_color = Color(0.45, 0.48, 0.36, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(16)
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
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)

	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.custom_minimum_size = Vector2(72, 72)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(logo)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "HUB / ROSTER"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Manage your mercenaries. Recruits are permanent until lost in mission."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.74, 0.69, 1))
	title_box.add_child(subtitle)

	_next_step = Label.new()
	_next_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_step.add_theme_color_override("font_color", Color(0.95, 0.90, 0.62, 1))
	_next_step.add_theme_font_size_override("font_size", 16)
	root.add_child(_next_step)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	# Left: roster panel
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.2
	left.add_theme_stylebox_override("panel", _panel_style())
	body.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)

	var ltitle := Label.new()
	ltitle.text = "YOUR ROSTER"
	ltitle.add_theme_font_size_override("font_size", 24)
	ltitle.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	lv.add_child(ltitle)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 16)
	lv.add_child(_status)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	lv.add_child(nav)

	var armory_btn := Button.new()
	armory_btn.text = "Go to Armory / Deploy"
	armory_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	nav.add_child(armory_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "Multiplayer Lobby"
	lobby_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
	nav.add_child(lobby_btn)

	var settings_btn := Button.new()
	settings_btn.text = "Settings"
	settings_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/settings.tscn"))
	nav.add_child(settings_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	nav.add_child(menu_btn)

	# Right: recruitment panel
	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_stylebox_override("panel", _panel_style())
	body.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)

	var rtitle := Label.new()
	rtitle.text = "RECRUIT MERCENARY"
	rtitle.add_theme_font_size_override("font_size", 24)
	rtitle.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	rv.add_child(rtitle)

	var rsub := Label.new()
	rsub.text = "Pick a class, review the weapon/role, then recruit. Max roster: 3."
	rsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rsub.add_theme_color_override("font_color", Color(0.72, 0.74, 0.69, 1))
	rv.add_child(rsub)

	for class_type in ["vanguard", "marksman", "support", "specialist"]:
		var b := Button.new()
		b.text = _class_button_text(class_type)
		b.pressed.connect(func(ct: String = class_type): _select_class(ct))
		rv.add_child(b)

	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_theme_color_override("font_color", Color(0.84, 0.84, 0.80, 1))
	rv.add_child(_detail)

	var recruit := Button.new()
	recruit.name = "RecruitButton"
	recruit.text = "Recruit Selected Class"
	recruit.pressed.connect(_on_recruit)
	rv.add_child(recruit)


func _class_button_text(class_type: String) -> String:
	var weapon := _content.get_weapon_for_class(class_type)
	var wname := str(weapon.get("name", class_type))
	var selected := " [SELECTED]" if class_type == _selected_class else ""
	return "%s  (%s)%s" % [class_type.capitalize(), wname, selected]


func _select_class(class_type: String) -> void:
	_selected_class = class_type
	_refresh()


func _class_description(class_type: String) -> String:
	match class_type:
		"vanguard":
			return "Frontline fighter. Reliable in close/mid fights and easier to keep alive."
		"marksman":
			return "Precision shooter. Strong at range, rewards careful aim."
		"support":
			return "Squad anchor. Balanced and dependable for sustained fights."
		"specialist":
			return "High-risk technical role. Lower margin for error, high payoff."
		_:
			return "Mercenary."


func _refresh() -> void:
	var lines: Array[String] = []
	lines.append("Roster: %d / 3" % GameState.roster.size())
	if GameState.roster.is_empty():
		lines.append("")
		lines.append("No mercenaries yet.")
		lines.append("1. Pick a class on the right.")
		lines.append("2. Press Recruit Selected Class.")
		lines.append("3. Go to Armory / Deploy.")
		_next_step.text = "Next step: Recruit your first mercenary, then go to Armory / Deploy."
	else:
		_next_step.text = "Next step: Open Armory / Deploy, select a contract, then Deploy."
		for merc in GameState.roster:
			var weapon := _content.get_weapon_for_class(merc.class_type)
			var wname := str(weapon.get("name", "Weapon"))
			lines.append("")
			lines.append("%s  [%s]" % [merc.merc_uuid, merc.class_type.capitalize()])
			lines.append("  Level %d | XP %d | HP %d/%d | %s" % [merc.level, merc.xp, merc.health, merc.max_health, merc.state])
			lines.append("  Weapon: %s" % wname)
	if GameState.last_result != "":
		lines.append("")
		lines.append("Last mission result: %s" % GameState.last_result)
	_status.text = "\n".join(lines)

	var weapon := _content.get_weapon_for_class(_selected_class)
	var wname := str(weapon.get("name", "Weapon"))
	var dmg := str(weapon.get("damage", "?"))
	var rng := str(weapon.get("range", "?"))
	var rof := str(weapon.get("fire_rate", "?"))
	_detail.text = "Selected: %s\n%s\n\nWeapon: %s\nDamage: %s | Range: %s | Fire rate: %s\n\nThis is the weapon this merc will use in missions." % [
		_selected_class.capitalize(),
		_class_description(_selected_class),
		wname,
		dmg,
		rng,
		rof,
	]

	var recruit_btn := find_child("RecruitButton", true, false) as Button
	if recruit_btn != null:
		recruit_btn.disabled = GameState.roster.size() >= 3
		recruit_btn.text = "Roster Full (3/3)" if GameState.roster.size() >= 3 else "Recruit Selected Class"


func _on_recruit() -> void:
	var merc := GameState.recruit_merc(_selected_class)
	if merc == null:
		_status.text += "\nRoster full (3/3)."
		return
	_refresh()
