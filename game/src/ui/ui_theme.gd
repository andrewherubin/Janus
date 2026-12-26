class_name UITheme
extends RefCounted

## Shared UI theme/style helpers for the Janus menu screens (headless-safe).

const COLOR_BG := Color(0.050, 0.060, 0.055, 1.0)
const COLOR_BG_DEEP := Color(0.032, 0.040, 0.036, 1.0)
const COLOR_PANEL := Color(0.095, 0.110, 0.098, 0.97)
const COLOR_PANEL_ALT := Color(0.072, 0.086, 0.076, 0.97)
const COLOR_CARD := Color(0.125, 0.145, 0.125, 0.97)
const COLOR_CARD_HOVER := Color(0.165, 0.190, 0.160, 0.98)
const COLOR_CARD_SELECTED := Color(0.190, 0.205, 0.150, 1.0)
const COLOR_BORDER := Color(0.290, 0.320, 0.240, 1.0)
const COLOR_BORDER_SOFT := Color(0.185, 0.215, 0.170, 1.0)
const COLOR_BORDER_STRONG := Color(0.560, 0.480, 0.280, 1.0)
const COLOR_GOLD := Color(0.900, 0.780, 0.450, 1.0)
const COLOR_GOLD_BRIGHT := Color(0.980, 0.880, 0.580, 1.0)
const COLOR_GOLD_DARK := Color(0.110, 0.095, 0.055, 1.0)
const COLOR_TEXT := Color(0.910, 0.920, 0.870, 1.0)
const COLOR_MUTED := Color(0.640, 0.680, 0.620, 1.0)
const COLOR_DIM := Color(0.450, 0.490, 0.440, 1.0)
const COLOR_SUCCESS := Color(0.580, 0.860, 0.600, 1.0)
const COLOR_WARNING := Color(0.960, 0.790, 0.380, 1.0)
const COLOR_DANGER := Color(0.940, 0.430, 0.370, 1.0)
const COLOR_INFO := Color(0.520, 0.760, 0.880, 1.0)
const COLOR_ACCENT_LINE := Color(0.520, 0.450, 0.250, 0.90)

const FONT_DISPLAY := 34
const FONT_TITLE := 26
const FONT_HEADING := 19
const FONT_BODY := 15
const FONT_SMALL := 13
const FONT_MICRO := 11

const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 14
const SPACE_LG := 20
const SPACE_XL := 28
const SCREEN_MARGIN_X := 28
const SCREEN_MARGIN_Y := 18

const RARITY_COLORS := {
	"common": Color(0.72, 0.76, 0.70, 1.0),
	"uncommon": Color(0.48, 0.80, 0.52, 1.0),
	"rare": Color(0.42, 0.70, 0.95, 1.0),
}


static func rarity_color(rarity: String) -> Color:
	return RARITY_COLORS.get(rarity.to_lower(), RARITY_COLORS["common"]) as Color


static func class_color(class_type: String) -> Color:
	return IdentityRules.class_accent(class_type)


static func apply_theme(control: Control) -> void:
	if control == null:
		return
	control.theme = build_theme()


static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_BODY
	theme.set_font_size("font_size", "Label", FONT_BODY)
	theme.set_color("font_color", "Label", COLOR_TEXT)

	var secondary := _button_style_set("secondary")
	theme.set_stylebox("normal", "Button", secondary["normal"])
	theme.set_stylebox("hover", "Button", secondary["hover"])
	theme.set_stylebox("pressed", "Button", secondary["pressed"])
	theme.set_stylebox("disabled", "Button", secondary["disabled"])
	theme.set_stylebox("focus", "Button", secondary["focus"])
	theme.set_color("font_color", "Button", secondary["fg"])
	theme.set_color("font_hover_color", "Button", secondary["fg_hover"])
	theme.set_color("font_pressed_color", "Button", secondary["fg_hover"])
	theme.set_color("font_focus_color", "Button", secondary["fg_hover"])
	theme.set_color("font_disabled_color", "Button", COLOR_DIM)
	theme.set_font_size("font_size", "Button", FONT_BODY)

	var line_normal := panel_box(COLOR_BG_DEEP, COLOR_BORDER, 1, 5, 8)
	line_normal.content_margin_left = 10.0
	line_normal.content_margin_right = 10.0
	var line_focus := panel_box(COLOR_BG_DEEP, COLOR_GOLD, 1, 5, 8)
	line_focus.content_margin_left = 10.0
	line_focus.content_margin_right = 10.0
	theme.set_stylebox("normal", "LineEdit", line_normal)
	theme.set_stylebox("focus", "LineEdit", line_focus)
	theme.set_color("font_color", "LineEdit", COLOR_TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", COLOR_DIM)
	theme.set_color("caret_color", "LineEdit", COLOR_GOLD)
	theme.set_font_size("font_size", "LineEdit", FONT_BODY)

	theme.set_color("font_color", "CheckButton", COLOR_TEXT)
	theme.set_color("font_hover_color", "CheckButton", COLOR_TEXT)
	theme.set_color("font_pressed_color", "CheckButton", COLOR_TEXT)
	theme.set_font_size("font_size", "CheckButton", FONT_BODY)

	var slider_track := panel_box(Color(0.16, 0.18, 0.15, 1.0), COLOR_BORDER_SOFT, 0, 3, 0)
	slider_track.content_margin_top = 3.0
	slider_track.content_margin_bottom = 3.0
	var slider_fill := panel_box(COLOR_GOLD.darkened(0.25), COLOR_GOLD, 0, 3, 0)
	slider_fill.content_margin_top = 3.0
	slider_fill.content_margin_bottom = 3.0
	theme.set_stylebox("slider", "HSlider", slider_track)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	theme.set_stylebox("background", "ProgressBar", panel_box(Color(0.11, 0.13, 0.11, 1.0), COLOR_BORDER_SOFT, 1, 4, 0))
	theme.set_stylebox("fill", "ProgressBar", panel_box(COLOR_GOLD, COLOR_GOLD, 0, 4, 0))
	theme.set_font_size("font_size", "ProgressBar", FONT_MICRO)
	return theme


static func panel_box(
	bg: Color,
	border: Color,
	border_width: int = 1,
	radius: int = 8,
	margin: int = 16
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box


static func _spaced_box(
	bg: Color,
	border: Color,
	border_width: int,
	radius: int,
	margin_h: int,
	margin_v: int
) -> StyleBoxFlat:
	var box := panel_box(bg, border, border_width, radius, 0)
	box.content_margin_left = float(margin_h)
	box.content_margin_right = float(margin_h)
	box.content_margin_top = float(margin_v)
	box.content_margin_bottom = float(margin_v)
	return box


static func _focus_box(accent: Color) -> StyleBoxFlat:
	var box := panel_box(Color(0.0, 0.0, 0.0, 0.0), accent, 2, 6, 0)
	box.draw_center = false
	return box


static func _card_box(bg: Color, border: Color, accent: Color, accent_width: int, radius: int = 7) -> StyleBoxFlat:
	var box := _spaced_box(bg, border, 1, radius, 10, 8)
	box.border_width_left = accent_width
	box.border_color = border
	if accent_width > 1:
		box.border_color = accent
	return box


static func _button_style_set(variant: String, accent: Color = COLOR_GOLD) -> Dictionary:
	match variant:
		"primary":
			return {
				"normal": _spaced_box(COLOR_GOLD, COLOR_GOLD_BRIGHT, 1, 6, 16, 10),
				"hover": _spaced_box(COLOR_GOLD_BRIGHT, Color(1.0, 0.96, 0.78, 1.0), 1, 6, 16, 10),
				"pressed": _spaced_box(COLOR_GOLD.darkened(0.16), COLOR_GOLD, 1, 6, 16, 10),
				"disabled": _spaced_box(Color(0.20, 0.21, 0.17, 0.9), COLOR_BORDER_SOFT, 1, 6, 16, 10),
				"focus": _focus_box(COLOR_GOLD_BRIGHT),
				"fg": COLOR_GOLD_DARK,
				"fg_hover": COLOR_GOLD_DARK,
			}
		"ghost":
			return {
				"normal": _spaced_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 6, 12, 8),
				"hover": _spaced_box(Color(0.16, 0.18, 0.15, 0.85), COLOR_BORDER_SOFT, 1, 6, 12, 8),
				"pressed": _spaced_box(Color(0.12, 0.14, 0.11, 0.95), COLOR_BORDER, 1, 6, 12, 8),
				"disabled": _spaced_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 6, 12, 8),
				"focus": _focus_box(COLOR_GOLD),
				"fg": COLOR_MUTED,
				"fg_hover": COLOR_TEXT,
			}
		"danger":
			return {
				"normal": _spaced_box(Color(0.20, 0.085, 0.075, 0.96), COLOR_DANGER.darkened(0.25), 1, 6, 14, 9),
				"hover": _spaced_box(Color(0.30, 0.11, 0.09, 0.98), COLOR_DANGER, 1, 6, 14, 9),
				"pressed": _spaced_box(Color(0.16, 0.065, 0.055, 1.0), COLOR_DANGER.darkened(0.2), 1, 6, 14, 9),
				"disabled": _spaced_box(Color(0.14, 0.11, 0.10, 0.8), COLOR_BORDER_SOFT, 1, 6, 14, 9),
				"focus": _focus_box(COLOR_DANGER),
				"fg": Color(1.0, 0.78, 0.72, 1.0),
				"fg_hover": Color(1.0, 0.90, 0.86, 1.0),
			}
		"card":
			return {
				"normal": _card_box(COLOR_CARD, COLOR_BORDER_SOFT, accent, 3),
				"hover": _card_box(COLOR_CARD_HOVER, COLOR_BORDER, accent, 3),
				"pressed": _card_box(COLOR_CARD_SELECTED, COLOR_BORDER, accent, 3),
				"disabled": _card_box(Color(0.09, 0.10, 0.09, 0.8), COLOR_BORDER_SOFT, COLOR_BORDER_SOFT, 3),
				"focus": _focus_box(accent),
				"fg": COLOR_TEXT,
				"fg_hover": COLOR_TEXT,
			}
		"card_selected":
			return {
				"normal": _card_box(COLOR_CARD_SELECTED, COLOR_BORDER, accent, 5),
				"hover": _card_box(COLOR_CARD_SELECTED.lightened(0.05), accent, accent, 5),
				"pressed": _card_box(COLOR_CARD_SELECTED, accent, accent, 5),
				"disabled": _card_box(Color(0.09, 0.10, 0.09, 0.8), COLOR_BORDER_SOFT, COLOR_BORDER_SOFT, 5),
				"focus": _focus_box(accent),
				"fg": COLOR_GOLD_BRIGHT,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"class":
			return {
				"normal": _card_box(COLOR_CARD, COLOR_BORDER_SOFT, accent, 4, 6),
				"hover": _card_box(COLOR_CARD_HOVER, COLOR_BORDER, accent, 4, 6),
				"pressed": _card_box(COLOR_CARD_SELECTED, COLOR_BORDER, accent, 4, 6),
				"disabled": _card_box(Color(0.09, 0.10, 0.09, 0.8), COLOR_BORDER_SOFT, COLOR_BORDER_SOFT, 4, 6),
				"focus": _focus_box(accent),
				"fg": COLOR_TEXT,
				"fg_hover": COLOR_TEXT,
			}
		"class_selected":
			return {
				"normal": _card_box(COLOR_CARD_SELECTED, accent, accent, 6, 6),
				"hover": _card_box(COLOR_CARD_SELECTED.lightened(0.05), accent, accent, 6, 6),
				"pressed": _card_box(COLOR_CARD_SELECTED, accent, accent, 6, 6),
				"disabled": _card_box(Color(0.09, 0.10, 0.09, 0.8), COLOR_BORDER_SOFT, COLOR_BORDER_SOFT, 6, 6),
				"focus": _focus_box(accent),
				"fg": COLOR_GOLD_BRIGHT,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		_:
			return {
				"normal": _spaced_box(COLOR_CARD, COLOR_BORDER, 1, 6, 14, 9),
				"hover": _spaced_box(COLOR_CARD_HOVER, COLOR_BORDER_STRONG, 1, 6, 14, 9),
				"pressed": _spaced_box(COLOR_CARD_SELECTED, COLOR_GOLD, 1, 6, 14, 9),
				"disabled": _spaced_box(Color(0.10, 0.11, 0.10, 0.8), COLOR_BORDER_SOFT, 1, 6, 14, 9),
				"focus": _focus_box(COLOR_GOLD),
				"fg": COLOR_TEXT,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}


static func style_button(button: Button, variant: String = "secondary", accent: Color = COLOR_GOLD) -> void:
	if button == null:
		return
	var styles := _button_style_set(variant, accent)
	button.add_theme_stylebox_override("normal", styles["normal"])
	button.add_theme_stylebox_override("hover", styles["hover"])
	button.add_theme_stylebox_override("pressed", styles["pressed"])
	button.add_theme_stylebox_override("disabled", styles["disabled"])
	button.add_theme_stylebox_override("focus", styles["focus"])
	button.add_theme_color_override("font_color", styles["fg"])
	button.add_theme_color_override("font_hover_color", styles["fg_hover"])
	button.add_theme_color_override("font_pressed_color", styles["fg_hover"])
	button.add_theme_color_override("font_focus_color", styles["fg_hover"])
	button.add_theme_color_override("font_disabled_color", COLOR_DIM)
	if variant in ["card", "card_selected", "class", "class_selected"]:
		button.add_theme_font_size_override("font_size", FONT_SMALL)
	else:
		button.add_theme_font_size_override("font_size", FONT_BODY)


static func style_card_button(button: Button, selected: bool, accent: Color, class_card: bool = false) -> void:
	if class_card:
		style_button(button, "class_selected" if selected else "class", accent)
	else:
		style_button(button, "card_selected" if selected else "card", accent)


static func make_button(
	text: String,
	variant: String = "secondary",
	min_size: Vector2 = Vector2(0.0, 38.0),
	accent: Color = COLOR_GOLD
) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	if variant in ["card", "card_selected", "class", "class_selected"]:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	style_button(button, variant, accent)
	return button


static func make_label(
	text: String,
	font_size: int = FONT_BODY,
	color: Color = COLOR_TEXT,
	wrap: bool = false
) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func make_section_title(text: String) -> Label:
	var label := make_label(text.to_upper(), FONT_HEADING, COLOR_GOLD, false)
	label.name = "SectionTitle"
	return label


static func make_divider(color: Color = COLOR_BORDER_SOFT, thickness: int = 1) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0.0, float(thickness))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func make_panel(kind: String = "panel", margin: int = 16) -> PanelContainer:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat
	match kind:
		"alt":
			style = panel_box(COLOR_PANEL_ALT, COLOR_BORDER_SOFT, 1, 8, margin)
		"hero":
			style = panel_box(COLOR_PANEL, COLOR_BORDER, 1, 10, margin)
			style.border_width_top = 2
			style.border_color = COLOR_BORDER_STRONG
		"status":
			style = panel_box(Color(0.10, 0.115, 0.085, 0.96), COLOR_BORDER, 1, 7, margin)
		"card":
			style = panel_box(COLOR_CARD, COLOR_BORDER_SOFT, 1, 7, margin)
		"banner":
			style = panel_box(Color(0.14, 0.13, 0.08, 0.96), COLOR_BORDER_STRONG, 1, 7, margin)
		_:
			style = panel_box(COLOR_PANEL, COLOR_BORDER, 1, 8, margin)
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func make_chip(text: String, color: Color, filled: bool = false) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "Chip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := make_label(text, FONT_MICRO, color, false)
	label.name = "ChipLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(label)
	restyle_chip(chip, color, filled)
	return chip


static func restyle_chip(chip: PanelContainer, color: Color, filled: bool = false) -> void:
	if chip == null:
		return
	var bg := color if filled else Color(color.r, color.g, color.b, 0.14)
	var border := color if filled else Color(color.r, color.g, color.b, 0.55)
	var style := _spaced_box(bg, border, 1, 10, 8, 3)
	chip.add_theme_stylebox_override("panel", style)
	chip.set_meta("chip_color", color)
	chip.set_meta("chip_filled", filled)
	var label := chip.get_node_or_null("ChipLabel") as Label
	if label != null:
		label.add_theme_color_override("font_color", COLOR_GOLD_DARK if filled else color)


static func set_chip_text(chip: PanelContainer, text: String) -> void:
	if chip == null:
		return
	var label := chip.get_node_or_null("ChipLabel") as Label
	if label != null:
		label.text = text


static func make_progress_bar(
	value: float,
	max_value: float,
	color: Color = COLOR_GOLD,
	min_height: float = 8.0
) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, min_height)
	bar.min_value = 0.0
	bar.max_value = maxf(1.0, max_value)
	bar.value = clampf(value, 0.0, bar.max_value)
	bar.add_theme_stylebox_override("background", _spaced_box(Color(0.11, 0.13, 0.11, 1.0), COLOR_BORDER_SOFT, 1, 4, 0, 0))
	bar.add_theme_stylebox_override("fill", _spaced_box(color, color, 0, 4, 0, 0))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


static func add_backdrop(parent: Control) -> void:
	if parent == null:
		return
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_BG_DEEP
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.115, 0.130, 0.110, 1.0), COLOR_BG, COLOR_BG_DEEP])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	var glow := TextureRect.new()
	glow.name = "BackdropGradient"
	glow.texture = tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(glow)

	var accent := ColorRect.new()
	accent.name = "BackdropAccent"
	accent.color = COLOR_ACCENT_LINE
	accent.set_anchors_preset(Control.PRESET_TOP_WIDE)
	accent.offset_bottom = 2.0
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(accent)


static func add_screen_margin(parent: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.name = "ScreenMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", SCREEN_MARGIN_X)
	margin.add_theme_constant_override("margin_top", SCREEN_MARGIN_Y)
	margin.add_theme_constant_override("margin_right", SCREEN_MARGIN_X)
	margin.add_theme_constant_override("margin_bottom", SCREEN_MARGIN_Y)
	parent.add_child(margin)
	return margin


static func build_header(
	parent: VBoxContainer,
	eyebrow: String,
	title_text: String,
	subtitle_text: String = ""
) -> Dictionary:
	var header := HBoxContainer.new()
	header.name = "ScreenHeader"
	header.add_theme_constant_override("separation", 14)
	parent.add_child(header)

	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "HeaderLogo"
		logo.texture = logo_tex as Texture2D
		logo.custom_minimum_size = Vector2(52.0, 52.0)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(logo)

	var title_box := VBoxContainer.new()
	title_box.name = "HeaderTitleBox"
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var eyebrow_label := make_label(eyebrow.to_upper(), FONT_MICRO, Color(0.74, 0.68, 0.43, 1.0), false)
	eyebrow_label.name = "HeaderEyebrow"
	title_box.add_child(eyebrow_label)

	var title := make_label(title_text, 30, COLOR_GOLD, false)
	title.name = "ScreenTitle"
	title_box.add_child(title)

	var subtitle: Label = null
	if subtitle_text != "":
		subtitle = make_label(subtitle_text, FONT_SMALL, COLOR_MUTED, true)
		subtitle.name = "HeaderSubtitle"
		title_box.add_child(subtitle)

	var right := HBoxContainer.new()
	right.name = "HeaderActions"
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	header.add_child(right)
	return {
		"root": header,
		"title_box": title_box,
		"title": title,
		"subtitle": subtitle,
		"right": right,
	}


static func make_footer_button(text: String, variant: String = "secondary", min_size: Vector2 = Vector2(150.0, 38.0)) -> Button:
	return make_button(text, variant, min_size)


static func set_label_color(label: Label, color: Color) -> void:
	if label != null:
		label.add_theme_color_override("font_color", color)
