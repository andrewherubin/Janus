extends Control

## Hub screen: mercenary roster, identity details, recruitment reveal and navigation.

var _status: Label
var _detail: Label
var _next_step: Label
var _identity_label: Label
var _reveal_label: Label
var _portrait: MercenaryPortrait
var _roster_box: VBoxContainer
var _class_buttons: Dictionary = {}
var _selected_class := "vanguard"
var _selected_merc_index := 0
var _reveal_text := ""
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
	subtitle.text = "Your mercenary company. Recruits have generated names, callsigns, origins, and field looks; they are permanent until lost in mission."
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
	left.size_flags_stretch_ratio = 1.25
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
	_status.add_theme_font_size_override("font_size", 15)
	lv.add_child(_status)

	_roster_box = VBoxContainer.new()
	_roster_box.name = "RosterBox"
	_roster_box.add_theme_constant_override("separation", 6)
	lv.add_child(_roster_box)

	var identity_panel := PanelContainer.new()
	identity_panel.name = "IdentityPanel"
	identity_panel.add_theme_stylebox_override("panel", _inner_panel_style())
	lv.add_child(identity_panel)

	var identity_row := HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 12)
	identity_panel.add_child(identity_row)

	_portrait = MercenaryPortrait.new()
	_portrait.name = "PortraitPreview"
	_portrait.custom_minimum_size = Vector2(120, 120)
	identity_row.add_child(_portrait)

	_identity_label = Label.new()
	_identity_label.name = "IdentityLabel"
	_identity_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_identity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity_label.add_theme_color_override("font_color", Color(0.88, 0.88, 0.82, 1))
	identity_row.add_child(_identity_label)

	_reveal_label = Label.new()
	_reveal_label.name = "RevealLabel"
	_reveal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reveal_label.add_theme_color_override("font_color", Color(0.64, 0.92, 0.66, 1))
	_reveal_label.add_theme_font_size_override("font_size", 15)
	_reveal_label.visible = false
	lv.add_child(_reveal_label)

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
	right.custom_minimum_size = Vector2(440, 0)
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
	rsub.text = "Pick a class, review the role and weapon, then recruit. Max roster: 3."
	rsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rsub.add_theme_color_override("font_color", Color(0.72, 0.74, 0.69, 1))
	rv.add_child(rsub)

	for class_type in ["vanguard", "marksman", "support", "specialist"]:
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(ct: String = class_type): _select_class(ct))
		_class_buttons[class_type] = b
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

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Each recruit gets a unique name, callsign, origin story, skin tone, uniform palette, helmet style, and class gear. Their look carries into missions."
	hint.add_theme_color_override("font_color", Color(0.62, 0.65, 0.58, 1))
	hint.add_theme_font_size_override("font_size", 13)
	rv.add_child(hint)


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


func _rebuild_roster_cards() -> void:
	for child in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	for i in range(GameState.roster.size()):
		var merc: MercenaryData = GameState.roster[i]
		var btn := Button.new()
		btn.name = "MercCard_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 54)
		var marker := "> " if i == _selected_merc_index else "  "
		var weapon := _content.get_weapon_for_class(merc.class_type)
		var wname := str(weapon.get("name", "Class weapon"))
		btn.text = "%s%s\n    %s | Lv %d | %s | %s | %s" % [
			marker,
			merc.display_name(),
			IdentityRules.role_title(merc.class_type),
			merc.level,
			merc.rarity.capitalize(),
			merc.state.capitalize(),
			wname,
		]
		var idx := i
		btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_merc(selected_idx))
		_roster_box.add_child(btn)


func _refresh_identity_panel() -> void:
	var merc := _selected_merc()
	if merc == null:
		_portrait.visible = false
		_portrait.set_merc(null)
		_identity_label.text = "No mercenaries yet.\nPick a class on the right and recruit your first mercenary."
		return
	_portrait.visible = true
	_portrait.set_merc(merc)
	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var wname := str(weapon.get("name", "Weapon"))
	var lines: Array[String] = []
	lines.append(merc.display_name())
	lines.append("%s | Rarity: %s" % [IdentityRules.role_title(merc.class_type), merc.rarity.capitalize()])
	lines.append("Level %d | XP %d total (%d / %d toward next level)" % [merc.level, merc.xp, into, needed])
	lines.append("HP %d/%d | Status: %s" % [merc.health, merc.max_health, merc.state.capitalize()])
	lines.append("Origin: %s" % IdentityRules.origin_label(merc.origin))
	lines.append(merc.background)
	lines.append("Look: %s" % IdentityRules.appearance_summary(merc))
	lines.append("Class weapon: %s" % wname)
	_identity_label.text = "\n".join(lines)


func _refresh() -> void:
	_sync_selected_index()
	_rebuild_roster_cards()
	_refresh_identity_panel()

	var roster_count := GameState.roster.size()
	_status.text = "Roster: %d / 3" % roster_count
	if GameState.last_result != "":
		_status.text += " | Last mission result: %s" % GameState.last_result
	if roster_count == 0:
		_next_step.text = "Next step: Recruit your first mercenary, then go to Armory / Deploy."
	else:
		_next_step.text = "Next step: Review recruits, pick your active mercenary, then open Armory / Deploy."

	_reveal_label.text = _reveal_text
	_reveal_label.visible = _reveal_text != ""

	for class_type in _class_buttons.keys():
		var b := _class_buttons[class_type] as Button
		if b != null:
			b.text = _class_button_text(str(class_type))

	var weapon := _content.get_weapon_for_class(_selected_class)
	var wname := str(weapon.get("name", "Weapon"))
	var dmg := str(weapon.get("damage", "?"))
	var rng := str(weapon.get("range", "?"))
	var rof := str(weapon.get("fire_rate", "?"))
	_detail.text = "Selected: %s\n%s\n\nWeapon: %s\nDamage: %s | Range: %s | Fire rate: %s\n\nRecruit preview: a new %s with a unique generated name, callsign, origin story, and field look." % [
		IdentityRules.role_title(_selected_class),
		_class_description(_selected_class),
		wname,
		dmg,
		rng,
		rof,
		_selected_class.capitalize(),
	]

	var recruit_btn := find_child("RecruitButton", true, false) as Button
	if recruit_btn != null:
		recruit_btn.disabled = roster_count >= 3
		recruit_btn.text = "Roster Full (3/3)" if roster_count >= 3 else "Recruit Selected Class"


func _select_merc(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	_selected_merc_index = index
	GameState.select_merc(GameState.roster[index].merc_uuid)
	_refresh()


func _on_recruit() -> void:
	var merc := GameState.recruit_merc(_selected_class)
	if merc == null:
		_status.text += "\nRoster full (3/3)."
		return
	_reveal_text = IdentityRules.recruit_reveal(merc)
	GameState.select_merc(merc.merc_uuid)
	_refresh()
