class_name PlatformBay
extends Button

## Reusable numbered platform/bay card: shows a static unarmed era mercenary
## model on a pedestal (drag to rotate) or a compact open/remote bay. Visual
## first: minimal name/role overlays and a single status chip. Previews render
## once per change, never continuously.

var slot_index: int = 0
var role: String = "occupant"
var selected: bool = false
var open_slot: bool = false
var compact_bay: bool = false
var _merc: MercenaryData = null
var _model: MercenaryModelPreview = null
var _model_signature: String = ""
var _vbox: VBoxContainer = null
var _top_row: HBoxContainer = null
var _name_row: HBoxContainer = null
var _bay_chip: PanelContainer = null
var _status_chip: PanelContainer = null
var _placeholder: PanelContainer = null
var _placeholder_glyph: CommandGlyph = null
var _placeholder_title: Label = null
var _placeholder_hint: Label = null
var _compact_glyph: CommandGlyph = null
var _name_label: Label = null
var _role_label: Label = null
var _meta_label: Label = null
var _detail_label: Label = null
var _page_active: bool = true
var _built: bool = false
var _player_side: String = ""
var _armed: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_body()


func _build_body() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var margin := MarginContainer.new()
	margin.name = "BayMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	_vbox = VBoxContainer.new()
	_vbox.name = "BayContent"
	_vbox.add_theme_constant_override("separation", 2)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_vbox)

	_top_row = HBoxContainer.new()
	_top_row.name = "BayTopRow"
	_top_row.add_theme_constant_override("separation", 5)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_top_row)

	_bay_chip = UITheme.make_chip("01", UITheme.COLOR_BRASS_PALE)
	_bay_chip.name = "BayNumberChip"
	_top_row.add_child(_bay_chip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_row.add_child(spacer)
	_status_chip = UITheme.make_chip("", UITheme.COLOR_DIM)
	_status_chip.name = "BayStatusChip"
	_top_row.add_child(_status_chip)

	_placeholder = UITheme.make_panel("inset", 8)
	_placeholder.name = "BayPlaceholder"
	_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vbox.add_child(_placeholder)
	var placeholder_col := VBoxContainer.new()
	placeholder_col.alignment = BoxContainer.ALIGNMENT_CENTER
	placeholder_col.add_theme_constant_override("separation", 3)
	placeholder_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder.add_child(placeholder_col)
	_placeholder_glyph = UITheme.make_glyph("mercenaries", 46.0, UITheme.COLOR_BRASS_PALE, 0.55)
	_placeholder_glyph.name = "BayPlaceholderGlyph"
	_placeholder_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	placeholder_col.add_child(_placeholder_glyph)
	_placeholder_title = UITheme.make_label("OPEN", UITheme.FONT_SMALL, UITheme.COLOR_BRASS_PALE, false)
	_placeholder_title.name = "BayPlaceholderTitle"
	_placeholder_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder_col.add_child(_placeholder_title)
	_placeholder_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_placeholder_hint.name = "BayPlaceholderHint"
	_placeholder_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder_col.add_child(_placeholder_hint)

	_name_row = HBoxContainer.new()
	_name_row.name = "BayNameRow"
	_name_row.add_theme_constant_override("separation", 5)
	_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_name_row)
	_compact_glyph = UITheme.make_glyph("plus", 16.0, UITheme.COLOR_BRASS_PALE, 0.8)
	_compact_glyph.name = "BayCompactGlyph"
	_compact_glyph.visible = false
	_compact_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name_row.add_child(_compact_glyph)
	_name_label = UITheme.make_label("", 14, UITheme.COLOR_GOLD_BRIGHT, false)
	_name_label.name = "BayName"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_row.add_child(_name_label)
	_role_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	_role_label.name = "BayRole"
	_role_label.clip_text = true
	_role_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_role_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_role_label)
	_meta_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_meta_label.name = "BayMeta"
	_meta_label.clip_text = true
	_meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_meta_label)
	_detail_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
	_detail_label.name = "BayDetail"
	_detail_label.visible = false
	_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_detail_label)


func configure(
	p_slot_index: int,
	p_merc: MercenaryData,
	p_role: String,
	p_selected: bool,
	p_status_text: String,
	p_status_color: Color = UITheme.COLOR_BRASS_PALE,
	p_name_text: String = "",
	p_role_text: String = "",
	p_meta_text: String = "",
	p_detail_text: String = "",
	preview_height: float = 220.0,
	p_compact: bool = false,
	p_open_slot: bool = false,
	placeholder_title: String = "OPEN",
	placeholder_hint: String = "",
	p_player_side: String = "",
	p_armed: bool = false
) -> void:
	ensure_built()
	slot_index = p_slot_index
	role = p_role
	selected = p_selected
	compact_bay = p_compact
	open_slot = p_open_slot
	_merc = p_merc
	_player_side = p_player_side
	_armed = p_armed
	custom_minimum_size.y = 64.0 if compact_bay else maxf(220.0, preview_height + 72.0)
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER if compact_bay else BoxContainer.ALIGNMENT_BEGIN
	var shown_merc := _merc if (not compact_bay and not open_slot) else null
	var accent := UITheme.COLOR_BRASS_PALE
	if _merc != null:
		accent = IdentityRules.side_accent(_player_side if _player_side != "" else EraContext.default_side())
	elif p_role == "open" or p_open_slot:
		accent = UITheme.COLOR_BORDER_STRONG
	UITheme.set_chip_text(_bay_chip, "%02d" % (p_slot_index + 1))
	_bay_chip.visible = not compact_bay
	UITheme.set_chip_text(_status_chip, p_status_text)
	UITheme.restyle_chip(_status_chip, p_status_color)
	_status_chip.visible = p_status_text != ""

	if shown_merc != null:
		_ensure_model()
		if _model != null:
			_model.visible = true
			_model.custom_minimum_size = Vector2(0.0, preview_height)
			var signature := _merc_signature(shown_merc)
			if _model_signature != signature or _model.get_merc() != shown_merc:
				_model.armed = _armed
				_model.player_side = _player_side
				_model_signature = signature
				_model.set_merc(shown_merc)
			else:
				_model.set_armed(_armed)
				_model.set_player_side(_player_side)
			_model.set_render_active(_page_active)
		_placeholder.visible = false
		_compact_glyph.visible = false
		_name_row.visible = true
		_name_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		_name_label.visible = true
		_name_label.text = shown_merc.display_name()
		_name_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_GOLD_BRIGHT if p_selected else UITheme.COLOR_TEXT))
		_role_label.visible = true
		_role_label.text = p_role_text if p_role_text != "" else _default_role_text(shown_merc)
		_role_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(accent))
		_meta_label.visible = true
		_meta_label.text = p_meta_text if p_meta_text != "" else _default_meta_text(shown_merc)
		_detail_label.text = ""
		_detail_label.visible = false
	else:
		if _model != null:
			_model.visible = false
			_model.set_render_active(false)
		_role_label.visible = false
		_meta_label.visible = false
		_detail_label.text = ""
		_detail_label.visible = false
		if compact_bay:
			_placeholder.visible = false
			_name_row.visible = true
			_compact_glyph.visible = true
			if p_open_slot:
				_name_row.alignment = BoxContainer.ALIGNMENT_CENTER
				_name_label.visible = false
				_name_label.text = ""
				_compact_glyph.set_glyph("plus", accent, 0.72)
			else:
				_name_row.alignment = BoxContainer.ALIGNMENT_BEGIN
				_name_label.visible = true
				_compact_glyph.set_glyph("signal", accent, 0.95)
				_name_label.add_theme_font_size_override("font_size", 12)
				_name_label.text = p_name_text if p_name_text != "" else "EMPTY"
				_name_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_GOLD_BRIGHT if p_selected else UITheme.COLOR_TEXT))
		else:
			_name_row.visible = false
			_name_row.alignment = BoxContainer.ALIGNMENT_BEGIN
			_name_label.visible = true
			_placeholder.visible = true
			_name_label.add_theme_font_size_override("font_size", 14)
			_placeholder.custom_minimum_size = Vector2(0.0, maxf(120.0, preview_height * 0.88))
			_placeholder_glyph.custom_minimum_size = Vector2(48.0, 48.0)
			_placeholder_glyph.set_glyph(
				"radio" if p_open_slot else ("mercenaries" if p_role == "unassigned" else "plus"),
				UITheme.COLOR_GOLD if p_selected else UITheme.COLOR_BRASS_PALE,
				0.82 if p_selected else 0.55
			)
			_placeholder_title.text = placeholder_title if placeholder_title != "" else ("OPEN LAN SLOT" if p_open_slot else "EMPTY BAY")
			_placeholder_title.visible = true
			_placeholder_hint.text = placeholder_hint
			_placeholder_hint.visible = placeholder_hint != ""

	tooltip_text = _build_tooltip(shown_merc, p_name_text, p_role_text, p_open_slot)
	UITheme.style_card_button(self, p_selected, accent)
	_name_label.add_theme_font_size_override("font_size", 12 if compact_bay else 14)


func _default_role_text(merc: MercenaryData) -> String:
	if merc == null:
		return ""
	var tier_text := str(merc.recruit_tier).capitalize()
	if merc.kit != null:
		return "%s / %s" % [tier_text, str(merc.kit.pattern_id).replace("_", " ").capitalize()]
	return tier_text


func _default_meta_text(merc: MercenaryData) -> String:
	if merc == null:
		return ""
	if merc.wounded:
		return "WOUNDED - 70 HP"
	return "FIT - 100 HP"


func _build_tooltip(merc: MercenaryData, name_text: String, role_text: String, is_open: bool) -> String:
	if merc != null:
		var role_line := role_text if role_text != "" else _default_role_text(merc)
		return "%s - %s" % [merc.display_name(), role_line]
	if is_open:
		return "Open LAN slot"
	if name_text != "":
		return "%s%s" % [name_text, (" - " + role_text) if role_text != "" else ""]
	return "Platform bay"


func _merc_signature(merc: MercenaryData) -> String:
	var kit_text := str(merc.kit.pattern_id) + ":" + str(merc.kit.tier) + ":" + ",".join(merc.kit.mods) if merc.kit != null else ""
	var look_text := ""
	var origin_text := ""
	if merc.look != null:
		look_text = "%s|%s|%s|%s" % [merc.look.skin_tone, merc.look.age, merc.look.build, merc.look.facial_hair]
	if merc.origin != null:
		origin_text = "%s|%s" % [merc.origin.origin_id, merc.origin.era_id]
	return "%s|%s|%s|%s|%s|%s" % [
		merc.merc_uuid, kit_text, look_text, origin_text, str(merc.wounded), _player_side,
	]


func set_armed(value: bool) -> void:
	if _armed == value:
		return
	_armed = value
	if _model != null:
		_model.armed = value
		_model.set_armed(value)


func _ensure_model() -> void:
	if _model != null:
		return
	_model = MercenaryModelPreview.new()
	_model.name = "BayModel"
	_model.custom_minimum_size = Vector2(0.0, 200.0)
	_model.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vbox.add_child(_model)
	_vbox.move_child(_model, 1)
	_model.gui_input.connect(_on_model_gui_input)


func _on_model_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			emit_signal("pressed")


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	var accent := UITheme.COLOR_BRASS_PALE
	if _merc != null and not open_slot:
		accent = IdentityRules.side_accent(_player_side if _player_side != "" else EraContext.default_side())
	UITheme.style_card_button(self, selected, accent)


func set_page_active(active: bool) -> void:
	_page_active = active
	if _model != null:
		_model.set_render_active(active)


func set_bay_visible(active: bool) -> void:
	visible = active
	if active and _model != null:
		_model.set_render_active(_page_active)
	elif _model != null:
		_model.set_render_active(false)


func get_model() -> MercenaryModelPreview:
	return _model


func get_merc() -> MercenaryData:
	return _merc


func is_selected() -> bool:
	return selected


func is_open_slot() -> bool:
	return open_slot
