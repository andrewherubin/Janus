class_name PlatformBay
extends Button

## Reusable numbered platform/bay card: shows a static unarmed era mercenary
## model on a pedestal (drag to rotate) or a lightweight placeholder for open
## multiplayer/roster slots. Previews render once per change, never continuously.

var slot_index: int = 0
var role: String = "occupant"
var selected: bool = false
var open_slot: bool = false
var compact_bay: bool = false
var _merc: MercenaryData = null
var _model: MercenaryModelPreview = null
var _model_signature: String = ""
var _vbox: VBoxContainer = null
var _bay_chip: PanelContainer = null
var _status_chip: PanelContainer = null
var _placeholder: PanelContainer = null
var _placeholder_emblem: CommandEmblem = null
var _placeholder_title: Label = null
var _placeholder_hint: Label = null
var _name_label: Label = null
var _role_label: Label = null
var _meta_label: Label = null
var _detail_label: Label = null
var _page_active: bool = true
var _built: bool = false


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
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 7)
	add_child(margin)

	_vbox = VBoxContainer.new()
	_vbox.name = "BayContent"
	_vbox.add_theme_constant_override("separation", 4)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_vbox)

	var top := HBoxContainer.new()
	top.name = "BayTopRow"
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(top)

	_bay_chip = UITheme.make_chip("BAY 01", UITheme.COLOR_BRASS_PALE)
	_bay_chip.name = "BayNumberChip"
	top.add_child(_bay_chip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	_status_chip = UITheme.make_chip("OPEN SLOT", UITheme.COLOR_DIM)
	_status_chip.name = "BayStatusChip"
	top.add_child(_status_chip)

	_placeholder = UITheme.make_panel("inset", 8)
	_placeholder.name = "BayPlaceholder"
	_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vbox.add_child(_placeholder)
	var placeholder_col := VBoxContainer.new()
	placeholder_col.alignment = BoxContainer.ALIGNMENT_CENTER
	placeholder_col.add_theme_constant_override("separation", 4)
	placeholder_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder.add_child(placeholder_col)
	_placeholder_emblem = UITheme.make_emblem(40.0, UITheme.COLOR_BRASS_PALE, 0.42)
	_placeholder_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	placeholder_col.add_child(_placeholder_emblem)
	_placeholder_title = UITheme.make_label("OPEN SLOT", UITheme.FONT_SMALL, UITheme.COLOR_BRASS_PALE, false)
	_placeholder_title.name = "BayPlaceholderTitle"
	_placeholder_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder_col.add_child(_placeholder_title)
	_placeholder_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_placeholder_hint.name = "BayPlaceholderHint"
	_placeholder_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder_col.add_child(_placeholder_hint)

	_name_label = UITheme.make_label("OPEN SLOT", 14, UITheme.COLOR_GOLD_BRIGHT, false)
	_name_label.name = "BayName"
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_name_label)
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
	preview_height: float = 150.0,
	p_compact: bool = false,
	p_open_slot: bool = false,
	placeholder_title: String = "OPEN SLOT",
	placeholder_hint: String = ""
) -> void:
	ensure_built()
	slot_index = p_slot_index
	role = p_role
	selected = p_selected
	compact_bay = p_compact
	open_slot = p_open_slot
	_merc = p_merc
	custom_minimum_size.y = 78.0 if compact_bay else maxf(190.0, preview_height + 116.0)
	var shown_merc := _merc if (not compact_bay and not open_slot) else null
	if not compact_bay and shown_merc != null:
		_meta_label.visible = true
	UITheme.set_chip_text(_bay_chip, "BAY %02d" % (p_slot_index + 1))
	var accent := UITheme.COLOR_BRASS_PALE
	if shown_merc != null:
		accent = IdentityRules.class_accent(shown_merc.class_type)
	elif p_role == "open":
		accent = UITheme.COLOR_BORDER_STRONG
	UITheme.set_chip_text(_status_chip, p_status_text)
	UITheme.restyle_chip(_status_chip, p_status_color)

	if shown_merc != null:
		_ensure_model()
		if _model != null:
			_model.visible = true
			_model.custom_minimum_size = Vector2(0.0, preview_height)
			var signature := _merc_signature(shown_merc)
			if _model_signature != signature or _model.get_merc() != shown_merc:
				_model_signature = signature
				_model.set_merc(shown_merc)
			_model.set_render_active(_page_active)
		_placeholder.visible = false
		_name_label.text = shown_merc.display_name()
		_name_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_GOLD_BRIGHT if p_selected else UITheme.COLOR_TEXT))
		_role_label.text = p_role_text if p_role_text != "" else IdentityRules.role_title(shown_merc.class_type)
		_role_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(accent))
		_meta_label.text = p_meta_text if p_meta_text != "" else _default_meta_text(shown_merc)
		_detail_label.text = p_detail_text
		_detail_label.visible = p_detail_text != ""
	else:
		if _model != null:
			_model.visible = false
			_model.set_render_active(false)
		_placeholder.visible = not compact_bay
		if compact_bay:
			_placeholder.custom_minimum_size = Vector2.ZERO
			_meta_label.visible = false
			_detail_label.visible = false
			_name_label.add_theme_font_size_override("font_size", 13)
		else:
			_meta_label.visible = true
			_name_label.add_theme_font_size_override("font_size", 14)
			_placeholder.custom_minimum_size = Vector2(0.0, maxf(90.0, preview_height * 0.72))
			_placeholder_emblem.custom_minimum_size = Vector2(42.0, 42.0)
			_placeholder_emblem.set_emblem_color(
				UITheme.COLOR_GOLD if p_selected else UITheme.COLOR_BRASS_PALE,
				0.72 if p_selected else 0.42
			)
			_placeholder_title.text = placeholder_title if placeholder_title != "" else ("OPEN SLOT" if p_open_slot else "UNASSIGNED")
			_placeholder_title.visible = true
			_placeholder_hint.text = placeholder_hint
			_placeholder_hint.visible = placeholder_hint != ""
			_meta_label.text = p_meta_text
			_detail_label.text = ""
			_detail_label.visible = false
		_name_label.text = p_name_text if p_name_text != "" else ("OPEN SLOT" if p_open_slot else "NO MERCENARY")
		_name_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_GOLD_BRIGHT if p_selected else (UITheme.COLOR_BRASS_PALE if p_open_slot else UITheme.COLOR_TEXT)))
		_role_label.text = p_role_text
		_role_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(accent))

	tooltip_text = _build_tooltip(shown_merc, p_name_text, p_role_text)
	UITheme.style_card_button(self, p_selected, accent)
	# style_card_button updates font size to FONT_SMALL; keep labels unaffected.
	_name_label.add_theme_font_size_override("font_size", 14)


func _default_meta_text(merc: MercenaryData) -> String:
	return "Lv %d  |  %s  |  %s  |  %s" % [
		merc.level,
		merc.rarity.capitalize(),
		merc.class_type.capitalize(),
		IdentityRules.origin_era_label(merc.origin_era),
	]


func _build_tooltip(merc: MercenaryData, name_text: String, role_text: String) -> String:
	if merc != null:
		return "%s - %s. Click to select. Drag the model to rotate." % [merc.display_name(), IdentityRules.role_title(merc.class_type)]
	if name_text != "":
		return "%s%s" % [name_text, (" - " + role_text) if role_text != "" else ""]
	return "Platform bay"


func _merc_signature(merc: MercenaryData) -> String:
	return "%s|%s|%s|%s|%s|%s|%s" % [
		merc.merc_uuid,
		merc.class_type,
		merc.uniform_palette,
		merc.helmet_variant,
		merc.gear_variant,
		merc.skin_tone,
		merc.origin_era,
	]


func _ensure_model() -> void:
	if _model != null:
		return
	_model = MercenaryModelPreview.new()
	_model.name = "BayModel"
	_model.custom_minimum_size = Vector2(0.0, 150.0)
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
		accent = IdentityRules.class_accent(_merc.class_type)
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
