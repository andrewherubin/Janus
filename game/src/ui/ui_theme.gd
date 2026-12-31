class_name UITheme
extends RefCounted

## Shared UI theme/style helpers for the Janus menu screens (headless-safe).
## Grounded WW1 command-post system: bone/olive/field-green panels, muted
## khaki/feldgrau side accents, brass highlights, restrained rust warnings and
## clear focus/hover hierarchy.

const CommandBackdropScript = preload("res://game/src/ui/command_backdrop.gd")
const PaperStyleScript = preload("res://game/src/ui/paper_style.gd")
const CommandEmblemScript = preload("res://game/src/ui/command_emblem.gd")
const CommandGlyphScript = preload("res://game/src/ui/command_glyph.gd")

const COLOR_BG := Color(0.050, 0.060, 0.055, 1.0)
const COLOR_BG_DEEP := Color(0.030, 0.038, 0.034, 1.0)
const COLOR_PANEL := Color(0.095, 0.112, 0.098, 0.975)
const COLOR_PANEL_ALT := Color(0.070, 0.085, 0.074, 0.975)
const COLOR_CARD := Color(0.122, 0.142, 0.122, 0.975)
const COLOR_CARD_HOVER := Color(0.162, 0.188, 0.158, 0.985)
const COLOR_CARD_SELECTED := Color(0.188, 0.205, 0.148, 1.0)
const COLOR_BORDER := Color(0.300, 0.330, 0.250, 1.0)
const COLOR_BORDER_SOFT := Color(0.185, 0.215, 0.170, 1.0)
const COLOR_BORDER_STRONG := Color(0.590, 0.500, 0.290, 1.0)
const COLOR_GOLD := Color(0.900, 0.780, 0.450, 1.0)
const COLOR_GOLD_BRIGHT := Color(0.980, 0.880, 0.580, 1.0)
const COLOR_GOLD_DARK := Color(0.110, 0.095, 0.055, 1.0)
const COLOR_TEXT := Color(0.915, 0.925, 0.875, 1.0)
const COLOR_MUTED := Color(0.650, 0.685, 0.625, 1.0)
const COLOR_DIM := Color(0.502, 0.541, 0.490, 1.0)
const COLOR_SUCCESS := Color(0.580, 0.860, 0.600, 1.0)
const COLOR_WARNING := Color(0.960, 0.790, 0.380, 1.0)
const COLOR_DANGER := Color(0.940, 0.430, 0.370, 1.0)
const COLOR_INFO := Color(0.520, 0.760, 0.880, 1.0)
const COLOR_ACCENT_LINE := Color(0.520, 0.450, 0.250, 0.90)
const COLOR_BRASS_DEEP := Color(0.235, 0.185, 0.090, 1.0)
const COLOR_BRASS_PALE := Color(0.745, 0.675, 0.445, 1.0)
const COLOR_OLIVE := Color(0.185, 0.215, 0.155, 1.0)
const COLOR_OLIVE_DEEP := Color(0.112, 0.135, 0.105, 1.0)
const COLOR_PAPER := Color(0.875, 0.840, 0.720, 1.0)
const COLOR_RUST := Color(0.720, 0.420, 0.250, 1.0)
const COLOR_SHADOW := Color(0.0, 0.0, 0.0, 0.34)
const COLOR_FOCUS := Color(0.980, 0.880, 0.580, 0.95)
const COLOR_KHAKI := Color(0.680, 0.550, 0.290, 1.0)
const COLOR_FELDGRAU := Color(0.440, 0.530, 0.510, 1.0)
const COLOR_MUD := Color(0.250, 0.215, 0.155, 1.0)

# Atmospheric UI palette for field sheets, ink typography and Somme fog light.
const COLOR_PAPER_LIGHT := Color(0.875, 0.835, 0.720, 1.0)
const COLOR_PAPER_INK := Color(0.105, 0.100, 0.078, 1.0)
const COLOR_PAPER_MUTED := Color(0.315, 0.290, 0.215, 1.0)
const COLOR_PAPER_RED := Color(0.455, 0.155, 0.110, 1.0)
const COLOR_PAPER_GREEN := Color(0.145, 0.255, 0.165, 1.0)
const COLOR_BONE := Color(0.910, 0.885, 0.800, 1.0)
const COLOR_FOG := Color(0.700, 0.735, 0.690, 1.0)
const COLOR_WARM_INK := Color(0.058, 0.066, 0.054, 1.0)
const COLOR_BRASS_GLOW := Color(0.980, 0.820, 0.500, 1.0)
const COLOR_EMBER := Color(0.920, 0.500, 0.260, 1.0)

const FONT_DISPLAY := 38
const FONT_TITLE := 28
const FONT_HEADING := 21
const FONT_BODY := 15
const FONT_SMALL := 13
const FONT_MICRO := 11

const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 14
const SPACE_LG := 20
const SPACE_XL := 28
const SCREEN_MARGIN_X := 26
const SCREEN_MARGIN_Y := 16

static var _display_font: Font = null

static func display_font() -> Font:
	if _display_font == null:
		var serif := SystemFont.new()
		serif.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Times New Roman", "DejaVu Serif"])
		serif.font_weight = 600
		serif.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_display_font = serif
	return _display_font



static func _audio_manager() -> Node:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


static func runtime_settings() -> Dictionary:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null or tree.root == null:
		return {}
	var game_state := tree.root.get_node_or_null("GameState")
	if game_state == null:
		return {}
	if game_state.has_method("runtime_settings"):
		var normalized: Variant = game_state.call("runtime_settings")
		if typeof(normalized) == TYPE_DICTIONARY:
			return normalized as Dictionary
	return {}


static func high_contrast_active() -> bool:
	var raw := runtime_settings()
	return bool(raw.get("high_contrast", false))


static func reduced_motion_active() -> bool:
	var raw := runtime_settings()
	return bool(raw.get("reduced_motion", false))


static func accessibility_text_color(color: Color) -> Color:
	if not high_contrast_active():
		return color
	var high := maxf(color.r, maxf(color.g, color.b))
	var low := minf(color.r, minf(color.g, color.b))
	if high - low > 0.22:
		var boosted := color.lightened(0.28)
		boosted.a = maxf(color.a, 0.98)
		return boosted
	var bright := maxf(color.r, maxf(color.g, 0.94))
	return Color(maxf(bright, 0.95), maxf(color.g, 0.96), maxf(color.b, 0.90), maxf(color.a, 0.96))


## WCAG 2.x relative luminance of an sRGB color (0..1), used to calculate the
## text/backdrop contrast ratio. Deterministic and headless-safe.
static func _channel_linear(channel: float) -> float:
	var c := clampf(channel, 0.0, 1.0)
	if c <= 0.04045:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)


static func relative_luminance(color: Color) -> float:
	return 0.2126 * _channel_linear(color.r) + 0.7152 * _channel_linear(color.g) + 0.0722 * _channel_linear(color.b)


## WCAG 2.x contrast ratio between two sRGB colors (1.0..21.0). Symmetric:
## swapping foreground/background yields the same ratio.
static func contrast_ratio(fg: Color, bg: Color) -> float:
	var fg_lum := relative_luminance(fg)
	var bg_lum := relative_luminance(bg)
	var lighter := maxf(fg_lum, bg_lum)
	var darker := minf(fg_lum, bg_lum)
	return (lighter + 0.05) / (darker + 0.05)


static func _play_ui_sound(sound_name: String) -> void:
	var manager := _audio_manager()
	if manager != null and manager.has_method("play_ui"):
		manager.call("play_ui", sound_name)


static func _wire_button_sounds(button: Button, variant: String, text: String) -> void:
	if button == null or button.has_meta("ui_sound_wired"):
		return
	button.set_meta("ui_sound_wired", true)
	var click_sound := AudioRules.ui_sound_for_button(variant, text)
	if not button.has_meta("ui_sound"):
		button.set_meta("ui_sound", click_sound)
	button.mouse_entered.connect(func() -> void: _play_ui_sound("ui_hover"))
	button.pressed.connect(func() -> void: _play_ui_sound(str(button.get_meta("ui_sound", "ui_click"))))


static func apply_theme(control: Control) -> void:
	if control == null:
		return
	control.theme = build_theme()
	var manager := _audio_manager()
	if manager != null and manager.has_method("enter_menu"):
		manager.call("enter_menu")


static func build_theme() -> Theme:
	var theme := Theme.new()
	var text_color := accessibility_text_color(COLOR_TEXT)
	var dim_color := accessibility_text_color(COLOR_DIM)
	var gold_color := accessibility_text_color(COLOR_GOLD)
	var gold_bright := accessibility_text_color(COLOR_GOLD_BRIGHT)
	theme.default_font_size = FONT_BODY
	theme.set_font_size("font_size", "Label", FONT_BODY)
	theme.set_color("font_color", "Label", text_color)

	var secondary := _button_style_set("secondary")
	theme.set_stylebox("normal", "Button", secondary["normal"])
	theme.set_stylebox("hover", "Button", secondary["hover"])
	theme.set_stylebox("pressed", "Button", secondary["pressed"])
	theme.set_stylebox("disabled", "Button", secondary["disabled"])
	theme.set_stylebox("focus", "Button", secondary["focus"])
	theme.set_color("font_color", "Button", accessibility_text_color(secondary["fg"]))
	theme.set_color("font_hover_color", "Button", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_pressed_color", "Button", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_focus_color", "Button", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_disabled_color", "Button", dim_color)
	theme.set_font_size("font_size", "Button", FONT_BODY)

	var line_normal := _spaced_box(Color(0.050, 0.064, 0.055, 1.0), COLOR_BORDER, 1, 5, 12, 8)
	line_normal.shadow_color = Color(0.0, 0.0, 0.0, 0.22)
	line_normal.shadow_size = 3
	line_normal.shadow_offset = Vector2(0.0, 1.0)
	var line_focus := _spaced_box(Color(0.062, 0.078, 0.064, 1.0), gold_color, 2, 5, 12, 8)
	line_focus.shadow_color = Color(gold_color.r, gold_color.g, gold_color.b, 0.18)
	line_focus.shadow_size = 4
	theme.set_stylebox("normal", "LineEdit", line_normal)
	theme.set_stylebox("focus", "LineEdit", line_focus)
	theme.set_color("font_color", "LineEdit", text_color)
	theme.set_color("font_placeholder_color", "LineEdit", dim_color)
	theme.set_color("caret_color", "LineEdit", gold_color)
	theme.set_font_size("font_size", "LineEdit", FONT_BODY)
	theme.set_stylebox("normal", "TextEdit", line_normal)
	theme.set_stylebox("focus", "TextEdit", line_focus)
	theme.set_color("font_color", "TextEdit", text_color)
	theme.set_color("font_readonly_color", "TextEdit", text_color)
	theme.set_color("caret_color", "TextEdit", gold_color)
	theme.set_font_size("font_size", "TextEdit", FONT_SMALL)
	theme.set_stylebox("normal", "OptionButton", secondary["normal"])
	theme.set_stylebox("hover", "OptionButton", secondary["hover"])
	theme.set_stylebox("pressed", "OptionButton", secondary["pressed"])
	theme.set_stylebox("disabled", "OptionButton", secondary["disabled"])
	theme.set_stylebox("focus", "OptionButton", secondary["focus"])
	theme.set_color("font_color", "OptionButton", accessibility_text_color(secondary["fg"]))
	theme.set_color("font_hover_color", "OptionButton", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_pressed_color", "OptionButton", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_focus_color", "OptionButton", accessibility_text_color(secondary["fg_hover"]))
	theme.set_color("font_disabled_color", "OptionButton", dim_color)
	theme.set_font_size("font_size", "OptionButton", FONT_SMALL)

	theme.set_color("font_color", "CheckButton", text_color)
	theme.set_color("font_hover_color", "CheckButton", gold_bright)
	theme.set_color("font_pressed_color", "CheckButton", text_color)
	theme.set_font_size("font_size", "CheckButton", FONT_BODY)

	var slider_track := _spaced_box(Color(0.11, 0.13, 0.11, 1.0), COLOR_BORDER_SOFT, 1, 4, 0, 4)
	slider_track.content_margin_top = 4.0
	slider_track.content_margin_bottom = 4.0
	var slider_fill := _spaced_box(COLOR_GOLD.darkened(0.25), COLOR_GOLD, 0, 4, 0, 4)
	slider_fill.content_margin_top = 4.0
	slider_fill.content_margin_bottom = 4.0
	theme.set_stylebox("slider", "HSlider", slider_track)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	var bar_bg := panel_box(Color(0.085, 0.105, 0.088, 1.0), COLOR_BORDER_SOFT, 1, 5, 0)
	bar_bg.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	bar_bg.shadow_size = 2
	bar_bg.shadow_offset = Vector2(0.0, 1.0)
	var bar_fill := panel_box(COLOR_GOLD, COLOR_GOLD_BRIGHT, 0, 5, 0)
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	theme.set_font_size("font_size", "ProgressBar", FONT_MICRO)
	theme.set_color("font_color", "ProgressBar", COLOR_TEXT)

	var tooltip := panel_box(Color(0.075, 0.090, 0.078, 0.98), COLOR_BORDER_STRONG, 1, 5, 8)
	tooltip.shadow_color = COLOR_SHADOW
	tooltip.shadow_size = 6
	tooltip.shadow_offset = Vector2(0.0, 2.0)
	theme.set_stylebox("panel", "TooltipPanel", tooltip)
	theme.set_color("font_color", "TooltipLabel", COLOR_TEXT)
	theme.set_font_size("font_size", "TooltipLabel", FONT_SMALL)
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
	if border_width > 0 and high_contrast_active():
		box.border_color = Color(0.97, 0.96, 0.88, 1.0)
		box.set_border_width_all(maxi(border_width, 2))
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.anti_aliasing = true
	return box


static func _shadowed(box: StyleBoxFlat, size: int = 6, alpha: float = 0.30, offset_y: float = 2.0) -> StyleBoxFlat:
	box.shadow_color = Color(0.0, 0.0, 0.0, alpha)
	box.shadow_size = size
	box.shadow_offset = Vector2(0.0, offset_y)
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
	var box := panel_box(Color(0.0, 0.0, 0.0, 0.0), accent, 2, 7, 0)
	box.draw_center = false
	box.expand_margin_left = 2.0
	box.expand_margin_right = 2.0
	box.expand_margin_top = 2.0
	box.expand_margin_bottom = 2.0
	box.shadow_color = Color(accent.r, accent.g, accent.b, 0.32)
	box.shadow_size = 4
	return box


static func _card_box(bg: Color, border: Color, accent: Color, accent_width: int, radius: int = 6) -> StyleBoxFlat:
	var box := _spaced_box(bg, border, 1, radius, 11, 8)
	_shadowed(box, 5, 0.30, 2.0)
	box.border_width_left = accent_width
	box.border_width_top = 1
	box.border_color = border
	if accent_width > 1:
		box.border_color = accent
	return box


static func _button_style_set(variant: String, accent: Color = COLOR_GOLD) -> Dictionary:
	match variant:
		"tab":
			var t_normal := _spaced_box(Color(0.045, 0.056, 0.048, 0.78), COLOR_BORDER_SOFT, 1, 4, 12, 8)
			t_normal.content_margin_left = 34.0
			t_normal.border_width_bottom = 2
			_shadowed(t_normal, 2, 0.18, 1.0)
			var t_hover := _spaced_box(Color(0.085, 0.100, 0.082, 0.94), COLOR_BORDER, 1, 4, 12, 8)
			t_hover.content_margin_left = 34.0
			t_hover.border_width_bottom = 2
			_shadowed(t_hover, 4, 0.24, 1.0)
			var t_pressed := _spaced_box(Color(0.105, 0.118, 0.090, 0.98), COLOR_BRASS_PALE, 1, 4, 12, 8)
			t_pressed.content_margin_left = 34.0
			t_pressed.border_width_bottom = 2
			var t_disabled := _spaced_box(Color(0.05, 0.055, 0.05, 0.7), COLOR_BORDER_SOFT, 1, 4, 12, 8)
			t_disabled.content_margin_left = 34.0
			t_disabled.border_width_bottom = 2
			return {
				"normal": t_normal,
				"hover": t_hover,
				"pressed": t_pressed,
				"disabled": t_disabled,
				"focus": _focus_box(COLOR_GOLD),
				"fg": COLOR_MUTED,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"tab_active":
			var a_normal := _spaced_box(Color(0.150, 0.142, 0.086, 0.98), COLOR_GOLD, 1, 4, 12, 8)
			a_normal.content_margin_left = 34.0
			a_normal.border_width_top = 0
			a_normal.border_width_left = 0
			a_normal.border_width_right = 0
			a_normal.border_width_bottom = 3
			a_normal.border_color = COLOR_GOLD_BRIGHT
			a_normal.shadow_color = Color(0.90, 0.78, 0.45, 0.16)
			a_normal.shadow_size = 6
			a_normal.shadow_offset = Vector2(0.0, 2.0)
			var a_hover := _spaced_box(Color(0.178, 0.166, 0.100, 0.99), COLOR_GOLD_BRIGHT, 1, 4, 12, 8)
			a_hover.content_margin_left = 34.0
			a_hover.border_width_top = 0
			a_hover.border_width_left = 0
			a_hover.border_width_right = 0
			a_hover.border_width_bottom = 3
			_shadowed(a_hover, 6, 0.30, 2.0)
			var a_disabled := _spaced_box(Color(0.10, 0.10, 0.08, 0.8), COLOR_BORDER_SOFT, 1, 4, 12, 8)
			a_disabled.content_margin_left = 34.0
			return {
				"normal": a_normal,
				"hover": a_hover,
				"pressed": a_normal,
				"disabled": a_disabled,
				"focus": _focus_box(COLOR_FOCUS),
				"fg": COLOR_GOLD_BRIGHT,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"subtab":
			var st_normal := _spaced_box(Color(0.055, 0.068, 0.058, 0.62), COLOR_BORDER_SOFT, 1, 4, 12, 6)
			var st_hover := _spaced_box(Color(0.090, 0.105, 0.086, 0.92), COLOR_BORDER, 1, 4, 12, 6)
			var st_disabled := _spaced_box(Color(0.05, 0.055, 0.05, 0.7), COLOR_BORDER_SOFT, 1, 4, 12, 6)
			return {
				"normal": st_normal,
				"hover": st_hover,
				"pressed": st_hover,
				"disabled": st_disabled,
				"focus": _focus_box(COLOR_GOLD),
				"fg": COLOR_MUTED,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"subtab_active":
			var sta_normal := _spaced_box(Color(0.185, 0.170, 0.104, 0.96), COLOR_BRASS_PALE, 1, 4, 12, 6)
			sta_normal.border_width_bottom = 2
			_shadowed(sta_normal, 4, 0.26, 2.0)
			var sta_hover := _spaced_box(Color(0.215, 0.192, 0.115, 0.99), COLOR_GOLD, 1, 4, 12, 6)
			sta_hover.border_width_bottom = 2
			return {
				"normal": sta_normal,
				"hover": sta_hover,
				"pressed": sta_normal,
				"disabled": sta_normal,
				"focus": _focus_box(COLOR_FOCUS),
				"fg": COLOR_GOLD_BRIGHT,
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"nav":
			var n_normal := _spaced_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			n_normal.border_width_bottom = 2
			n_normal.border_color = Color(0.0, 0.0, 0.0, 0.0)
			var n_hover := _spaced_box(Color(0.16, 0.145, 0.090, 0.24), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			n_hover.border_width_bottom = 2
			n_hover.border_color = Color(0.72, 0.63, 0.40, 0.45)
			var n_pressed := _spaced_box(Color(0.16, 0.145, 0.090, 0.38), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			n_pressed.border_width_bottom = 2
			n_pressed.border_color = COLOR_BRASS_PALE
			var n_disabled := _spaced_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			return {
				"normal": n_normal, "hover": n_hover, "pressed": n_pressed, "disabled": n_disabled,
				"focus": _focus_box(COLOR_FOCUS), "fg": Color(0.690, 0.715, 0.660, 1.0), "fg_hover": COLOR_BONE,
			}
		"nav_active":
			var na_normal := _spaced_box(Color(0.20, 0.175, 0.100, 0.54), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			na_normal.border_width_bottom = 2
			na_normal.border_color = COLOR_BRASS_GLOW
			na_normal.shadow_color = Color(0.95, 0.78, 0.42, 0.14)
			na_normal.shadow_size = 6
			var na_hover := _spaced_box(Color(0.24, 0.200, 0.112, 0.68), Color(0.0, 0.0, 0.0, 0.0), 0, 0, 14, 8)
			na_hover.border_width_bottom = 2
			na_hover.border_color = COLOR_BRASS_GLOW
			return {
				"normal": na_normal, "hover": na_hover, "pressed": na_normal, "disabled": na_normal,
				"focus": _focus_box(COLOR_FOCUS), "fg": COLOR_BONE, "fg_hover": Color(1.0, 0.95, 0.82, 1.0),
			}
		"ink":
			var i_normal := _spaced_box(Color(0.14, 0.12, 0.08, 0.10), Color(0.20, 0.17, 0.10, 0.55), 1, 2, 12, 7)
			var i_hover := _spaced_box(Color(0.14, 0.12, 0.08, 0.22), Color(0.40, 0.14, 0.10, 0.85), 1, 2, 12, 7)
			var i_pressed := _spaced_box(Color(0.14, 0.12, 0.08, 0.30), Color(0.40, 0.14, 0.10, 0.95), 1, 2, 12, 7)
			return {
				"normal": i_normal, "hover": i_hover, "pressed": i_pressed, "disabled": _spaced_box(Color(0.14, 0.12, 0.08, 0.04), Color(0.20, 0.17, 0.10, 0.25), 1, 2, 12, 7),
				"focus": _focus_box(Color(0.42, 0.24, 0.10, 0.9)), "fg": COLOR_PAPER_INK, "fg_hover": COLOR_PAPER_RED,
			}
		"ink_primary":
			var ip_normal := _spaced_box(Color(0.42, 0.15, 0.10, 0.94), Color(0.62, 0.24, 0.16, 0.95), 1, 2, 15, 8)
			_shadowed(ip_normal, 4, 0.30, 2.0)
			var ip_hover := _spaced_box(Color(0.52, 0.19, 0.12, 0.98), Color(0.78, 0.34, 0.22, 1.0), 1, 2, 15, 8)
			_shadowed(ip_hover, 5, 0.34, 2.0)
			return {
				"normal": ip_normal, "hover": ip_hover, "pressed": ip_normal, "disabled": _spaced_box(Color(0.22, 0.20, 0.15, 0.55), Color(0.32, 0.29, 0.22, 0.55), 1, 2, 15, 8),
				"focus": _focus_box(Color(0.42, 0.24, 0.10, 0.9)), "fg": Color(0.96, 0.90, 0.78, 1.0), "fg_hover": Color(1.0, 0.96, 0.86, 1.0),
			}
		"primary":
			var p_normal := _spaced_box(COLOR_GOLD, COLOR_GOLD_BRIGHT, 1, 4, 18, 11)
			_shadowed(p_normal, 6, 0.34, 2.0)
			var p_hover := _spaced_box(COLOR_GOLD_BRIGHT, Color(1.0, 0.96, 0.78, 1.0), 1, 4, 18, 11)
			_shadowed(p_hover, 8, 0.38, 3.0)
			var p_pressed := _spaced_box(COLOR_GOLD.darkened(0.16), COLOR_GOLD, 1, 4, 18, 11)
			_shadowed(p_pressed, 2, 0.28, 1.0)
			p_pressed.expand_margin_top = 1.0
			var p_disabled := _spaced_box(Color(0.20, 0.21, 0.17, 0.9), COLOR_BORDER_SOFT, 1, 4, 18, 11)
			return {
				"normal": p_normal,
				"hover": p_hover,
				"pressed": p_pressed,
				"disabled": p_disabled,
				"focus": _focus_box(COLOR_FOCUS),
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
				"fg_hover": COLOR_GOLD_BRIGHT,
			}
		"danger":
			var d_normal := _spaced_box(Color(0.20, 0.085, 0.075, 0.96), COLOR_DANGER.darkened(0.25), 1, 6, 14, 9)
			_shadowed(d_normal, 4, 0.24, 2.0)
			var d_hover := _spaced_box(Color(0.30, 0.11, 0.09, 0.98), COLOR_DANGER, 1, 6, 14, 9)
			_shadowed(d_hover, 5, 0.28, 2.0)
			return {
				"normal": d_normal,
				"hover": d_hover,
				"pressed": _spaced_box(Color(0.16, 0.065, 0.055, 1.0), COLOR_DANGER.darkened(0.2), 1, 6, 14, 9),
				"disabled": _spaced_box(Color(0.14, 0.11, 0.10, 0.8), COLOR_BORDER_SOFT, 1, 6, 14, 9),
				"focus": _focus_box(COLOR_DANGER),
				"fg": Color(1.0, 0.80, 0.74, 1.0),
				"fg_hover": Color(1.0, 0.92, 0.88, 1.0),
			}
		"card":
			return {
				"normal": _card_box(COLOR_CARD, COLOR_BORDER_SOFT, accent, 3),
				"hover": _card_box(COLOR_CARD_HOVER, COLOR_BORDER_STRONG, accent, 3),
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
				"hover": _card_box(COLOR_CARD_HOVER, COLOR_BORDER_STRONG, accent, 4, 6),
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
			var s_normal := _spaced_box(Color(0.082, 0.098, 0.083, 0.96), COLOR_BORDER, 1, 5, 14, 9)
			_shadowed(s_normal, 4, 0.24, 2.0)
			var s_hover := _spaced_box(Color(0.128, 0.148, 0.120, 0.99), COLOR_BORDER_STRONG, 1, 5, 14, 9)
			_shadowed(s_hover, 6, 0.30, 2.0)
			var s_pressed := _spaced_box(Color(0.168, 0.172, 0.118, 1.0), COLOR_GOLD, 1, 5, 14, 9)
			var s_disabled := _spaced_box(Color(0.070, 0.080, 0.072, 0.8), COLOR_BORDER_SOFT, 1, 5, 14, 9)
			return {
				"normal": s_normal,
				"hover": s_hover,
				"pressed": s_pressed,
				"disabled": s_disabled,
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
	button.add_theme_color_override("font_color", accessibility_text_color(styles["fg"]))
	button.add_theme_color_override("font_hover_color", accessibility_text_color(styles["fg_hover"]))
	button.add_theme_color_override("font_pressed_color", accessibility_text_color(styles["fg_hover"]))
	button.add_theme_color_override("font_focus_color", accessibility_text_color(styles["fg_hover"]))
	button.add_theme_color_override("font_disabled_color", accessibility_text_color(COLOR_DIM))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if variant in ["card", "card_selected", "class", "class_selected"]:
		button.add_theme_font_size_override("font_size", FONT_SMALL)
	elif variant in ["tab", "tab_active"]:
		button.add_theme_font_size_override("font_size", 14)
	elif variant in ["subtab", "subtab_active"]:
		button.add_theme_font_size_override("font_size", FONT_SMALL)
	elif variant in ["nav", "nav_active"]:
		button.add_theme_font_size_override("font_size", 15)
	elif variant in ["ink", "ink_primary"]:
		button.add_theme_font_size_override("font_size", FONT_SMALL)
	else:
		button.add_theme_font_size_override("font_size", FONT_BODY)
	if not button.has_meta("ui_sound"):
		button.set_meta("ui_sound", AudioRules.ui_sound_for_button(variant, button.text))
	_wire_button_sounds(button, variant, button.text)


static func style_card_button(button: Button, selected: bool, accent: Color, class_card: bool = false) -> void:
	if class_card:
		style_button(button, "class_selected" if selected else "class", accent)
	else:
		style_button(button, "card_selected" if selected else "card", accent)


static func style_option_button(button: Button, selected: bool, accent: Color = COLOR_GOLD) -> void:
	if button == null:
		return
	style_button(button, "card_selected" if selected else "card", accent)
	for style_name in ["normal", "hover", "pressed", "disabled"]:
		var box := button.get_theme_stylebox(style_name) as StyleBoxFlat
		if box == null:
			continue
		box.content_margin_left = 4.0
		box.content_margin_right = 4.0
		box.content_margin_top = 4.0
		box.content_margin_bottom = 4.0
	button.add_theme_font_size_override("font_size", FONT_MICRO)


static func make_button(
	text: String,
	variant: String = "secondary",
	min_size: Vector2 = Vector2(0.0, 38.0),
	accent: Color = COLOR_GOLD
) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_ALL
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
	label.add_theme_color_override("font_color", accessibility_text_color(color))
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func make_display_label(
	text: String,
	font_size: int = FONT_TITLE,
	color: Color = COLOR_GOLD,
	wrap: bool = false
) -> Label:
	var label := make_label(text, font_size, color, wrap)
	label.add_theme_font_override("font", display_font())
	return label


static func make_kicker(text: String, color: Color = COLOR_BRASS_PALE) -> Label:
	var label := make_label(text.to_upper(), FONT_MICRO, color, false)
	label.name = "Kicker"
	return label


static func make_section_title(text: String) -> Label:
	var label := make_display_label(text.to_upper(), FONT_HEADING, COLOR_GOLD, false)
	label.name = "SectionTitle"
	return label


static func make_section_header(
	text: String,
	hint: String = "",
	accent: Color = COLOR_GOLD
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SectionHeader"
	row.add_theme_constant_override("separation", 9)
	var rail := ColorRect.new()
	rail.name = "SectionRail"
	rail.color = accent
	rail.custom_minimum_size = Vector2(3.0, 19.0)
	rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rail)
	var title := make_section_title(text)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	if hint != "":
		var hint_label := make_label(hint.to_upper(), FONT_MICRO, COLOR_DIM, false)
		hint_label.name = "SectionHint"
		hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(hint_label)
	return row


static func make_divider(color: Color = COLOR_BORDER_SOFT, thickness: int = 1) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0.0, float(thickness))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func make_panel(kind: String = "panel", margin: int = 16) -> PanelContainer:
	var panel := PanelContainer.new()
	match kind:
		"alt":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.035, 0.043, 0.036, 0.82), Color(0.36, 0.31, 0.21, 0.45), 1, 1, margin))
		"inset":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.020, 0.026, 0.022, 0.74), Color(0.34, 0.29, 0.20, 0.40), 1, 1, margin))
		"hero":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.050, 0.061, 0.050, 0.93), Color(0.62, 0.52, 0.33, 0.62), 1, 2, margin))
		"status":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.040, 0.050, 0.041, 0.88), Color(0.52, 0.44, 0.28, 0.55), 1, 1, margin))
		"card":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.056, 0.068, 0.054, 0.88), Color(0.34, 0.29, 0.20, 0.50), 1, 2, margin))
		"banner":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.095, 0.085, 0.052, 0.90), Color(0.64, 0.52, 0.31, 0.72), 1, 2, margin))
		"brass":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.100, 0.088, 0.050, 0.92), Color(0.72, 0.60, 0.36, 0.82), 1, 2, margin))
		"rail":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.040, 0.050, 0.041, 0.88), Color(0.64, 0.53, 0.31, 0.65), 1, 1, margin))
		"modal":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.050, 0.060, 0.050, 0.97), Color(0.68, 0.57, 0.35, 0.70), 1, 2, margin))
		_:
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.045, 0.055, 0.046, 0.88), Color(0.44, 0.38, 0.25, 0.55), 1, 2, margin))
	return panel


static func restyle_panel(
	panel: PanelContainer,
	kind: String = "panel",
	margin: int = 16,
	accent: Color = COLOR_GOLD
) -> void:
	if panel == null:
		return
	match kind:
		"alt", "inset":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.030, 0.038, 0.032, 0.80), Color(0.34, 0.29, 0.20, 0.42), 1, 1, margin))
		"hero":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.050, 0.061, 0.050, 0.93), accent, 1, 2, margin))
		"status":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.040, 0.050, 0.041, 0.88), accent, 1, 1, margin))
		"card":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.056, 0.068, 0.054, 0.88), Color(0.34, 0.29, 0.20, 0.50), 1, 2, margin))
		"banner":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.095, 0.085, 0.052, 0.90), accent, 1, 2, margin))
		"rail":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.040, 0.050, 0.041, 0.88), accent, 1, 1, margin))
		"modal":
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.050, 0.060, 0.050, 0.97), accent, 1, 2, margin))
		_:
			panel.add_theme_stylebox_override("panel", panel_box(Color(0.045, 0.055, 0.046, 0.88), Color(0.44, 0.38, 0.25, 0.55), 1, 2, margin))


static func make_emblem(size_px: float = 44.0, color: Color = COLOR_GOLD, alpha: float = 0.9) -> CommandEmblem:
	var emblem := CommandEmblemScript.new() as CommandEmblem
	emblem.name = "Emblem"
	emblem.custom_minimum_size = Vector2(size_px, size_px)
	emblem.emblem_color = color
	emblem.line_alpha = alpha
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return emblem


static func make_glyph(
	glyph_name: String,
	size_px: float = 22.0,
	color: Color = COLOR_BRASS_PALE,
	alpha: float = 0.9
) -> CommandGlyph:
	var glyph := CommandGlyphScript.new() as CommandGlyph
	glyph.name = "Glyph"
	glyph.custom_minimum_size = Vector2(size_px, size_px)
	glyph.glyph = glyph_name
	glyph.glyph_color = accessibility_text_color(color)
	glyph.line_alpha = alpha
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return glyph


static func add_button_glyph(
	button: Button,
	glyph_name: String,
	color: Color = COLOR_BRASS_PALE,
	glyph_size: float = 17.0,
	left_pad: float = 10.0
) -> CommandGlyph:
	if button == null:
		return null
	var glyph := make_glyph(glyph_name, glyph_size, color, 0.92)
	glyph.name = "ButtonGlyph"
	button.add_child(glyph)
	var has_text := button.text.strip_edges() != ""
	if has_text:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for style_name in ["normal", "hover", "pressed", "disabled"]:
			var box := button.get_theme_stylebox(style_name) as StyleBoxFlat
			if box == null:
				continue
			var current_left := box.content_margin_left
			if current_left < 0.0:
				current_left = float(maxi(0, int(round(left_pad))))
			box.content_margin_left = maxf(current_left, left_pad + glyph_size + 6.0)
		glyph.anchor_left = 0.0
		glyph.anchor_right = 0.0
		glyph.anchor_top = 0.5
		glyph.anchor_bottom = 0.5
		glyph.offset_left = left_pad
		glyph.offset_right = left_pad + glyph_size
		glyph.offset_top = -glyph_size * 0.5
		glyph.offset_bottom = glyph_size * 0.5
	else:
		glyph.anchor_left = 0.5
		glyph.anchor_right = 0.5
		glyph.anchor_top = 0.5
		glyph.anchor_bottom = 0.5
		glyph.offset_left = -glyph_size * 0.5
		glyph.offset_right = glyph_size * 0.5
		glyph.offset_top = -glyph_size * 0.5
		glyph.offset_bottom = glyph_size * 0.5
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return glyph


static func style_swatch_button(button: Button, swatch: Color, selected: bool) -> void:
	if button == null:
		return
	var border := Color(0.98, 0.90, 0.62, 1.0) if selected else Color(0.22, 0.24, 0.19, 1.0)
	var normal := _spaced_box(swatch.darkened(0.10), border, 2 if selected else 1, 5, 4, 4)
	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	normal.shadow_size = 4 if selected else 2
	normal.shadow_offset = Vector2(0.0, 1.0)
	if selected:
		normal.border_width_bottom = 3
	var hover := _spaced_box(swatch.lightened(0.08), COLOR_GOLD_BRIGHT if selected else COLOR_BORDER_STRONG, 2 if selected else 1, 5, 4, 4)
	_shadowed(hover, 4, 0.28, 1.0)
	var pressed := _spaced_box(swatch.lightened(0.16), COLOR_GOLD_BRIGHT, 2, 5, 4, 4)
	var disabled := _spaced_box(swatch.darkened(0.42), COLOR_BORDER_SOFT, 1, 5, 4, 4)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", _focus_box(COLOR_FOCUS))
	button.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("swatch_color", swatch)
	button.set_meta("swatch_selected", selected)
	if not button.has_meta("ui_sound_wired"):
		wire_button_sound(button, "ui_click")


static func wire_button_sound(button: Button, sound_name: String = "ui_click") -> void:
	if button == null:
		return
	if not button.has_meta("ui_sound"):
		button.set_meta("ui_sound", sound_name)
	if button.has_meta("ui_sound_wired"):
		return
	button.set_meta("ui_sound_wired", true)
	button.mouse_entered.connect(func() -> void: _play_ui_sound("ui_hover"))
	button.pressed.connect(func() -> void: _play_ui_sound(str(button.get_meta("ui_sound", sound_name))))


static func make_meter_row(
	label_text: String,
	value_text: String,
	ratio: float,
	color: Color = COLOR_GOLD,
	label_width: float = 64.0
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "MeterRow"
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := make_label(label_text.to_upper(), FONT_MICRO, COLOR_MUTED, false)
	key.custom_minimum_size = Vector2(label_width, 0.0)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(key)
	var bar := make_progress_bar(clampf(ratio, 0.0, 1.0) * 100.0, 100.0, color, 6.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.name = "MeterBar"
	row.add_child(bar)
	var value := make_label(value_text, FONT_MICRO, accessibility_text_color(color), false)
	value.custom_minimum_size = Vector2(36.0, 0.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.name = "MeterValue"
	row.add_child(value)
	return row


static func make_gear_pips(equipped: int, capacity: int, color: Color = COLOR_GOLD, pip_size: float = 7.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "GearPips"
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(maxi(0, capacity)):
		var dot := make_status_dot(color if i < equipped else Color(0.22, 0.24, 0.20, 1.0), pip_size)
		dot.name = "Pip_%d" % i
		row.add_child(dot)
	return row


static func gear_variant_glyph(variant: String) -> String:
	match variant:
		"ammo_bandolier":
			return "kit_ammo"
		"armor_plate":
			return "kit_a"
		"binoculars":
			return "kit_optics"
		"camo_veil", "scrim":
			return "kit_b"
		"medic_satchel", "first_aid_satchel":
			return "kit_medic"
		"radio_pack", "field_telephone":
			return "kit_radio"
		"tool_pack", "entrenching_tool", "wire_cutters":
			return "kit_tools"
		"demo_charges", "demolition_satchel", "smoke_bomb":
			return "kit_demo"
		_:
			return "gear"


static func helmet_variant_glyph(variant: String) -> String:
	match variant:
		"brodie":
			return "brodie"
		"brodie_netted":
			return "brodie_netted"
		"stahlhelm":
			return "stahlhelm"
		"stahlhelm_netted":
			return "stahlhelm_netted"
		"netted":
			return "helmet_netted"
		"field_cap":
			return "helmet_cap"
		_:
			return "brodie"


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
	var bg := color if filled else Color(color.r, color.g, color.b, 0.10)
	var border := color if filled else Color(color.r, color.g, color.b, 0.46)
	var style := _spaced_box(bg, border, 1, 1, 7, 2)
	chip.add_theme_stylebox_override("panel", style)
	chip.set_meta("chip_color", color)
	chip.set_meta("chip_filled", filled)
	var label := chip.find_child("ChipLabel", true, false) as Label
	if label != null:
		label.add_theme_color_override("font_color", COLOR_GOLD_DARK if filled else color)


static func set_chip_text(chip: PanelContainer, text: String) -> void:
	if chip == null:
		return
	var label := chip.find_child("ChipLabel", true, false) as Label
	if label != null:
		label.text = text


static func make_keycap(text: String, accent: Color = COLOR_GOLD) -> PanelContainer:
	var keycap := PanelContainer.new()
	keycap.name = "Keycap"
	keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _spaced_box(Color(0.075, 0.090, 0.078, 0.98), accent, 1, 4, 8, 3)
	style.border_width_bottom = 3
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0.0, 1.0)
	keycap.add_theme_stylebox_override("panel", style)
	var label := make_label(text.to_upper(), FONT_MICRO, accent, false)
	label.name = "KeycapLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keycap.add_child(label)
	return keycap


static func make_status_dot(color: Color, size_px: float = 8.0) -> Panel:
	var dot := Panel.new()
	dot.name = "StatusDot"
	dot.custom_minimum_size = Vector2(size_px, size_px)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := panel_box(color, color, 0, int(size_px), 0)
	style.shadow_color = Color(color.r, color.g, color.b, 0.45)
	style.shadow_size = 3
	dot.add_theme_stylebox_override("panel", style)
	return dot


static func make_stat_tile(
	label_text: String,
	value_text: String,
	accent: Color = COLOR_GOLD,
	value_size: int = 15,
	min_width: float = 0.0
) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "StatTile"
	tile.custom_minimum_size = Vector2(min_width, 0.0)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := panel_box(Color(0.072, 0.088, 0.076, 0.96), COLOR_BORDER_SOFT, 1, 5, 8)
	style.border_width_top = 2
	style.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	tile.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(col)
	var key := make_label(label_text.to_upper(), FONT_MICRO, COLOR_DIM, false)
	key.name = "TileLabel"
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(key)
	var value := make_label(value_text, value_size, COLOR_TEXT, false)
	value.name = "TileValue"
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(value)
	tile.set_meta("value_label", value)
	tile.set_meta("label_label", key)
	return tile


static func set_stat_tile(tile: PanelContainer, value_text: String, accent: Color = COLOR_GOLD) -> void:
	if tile == null:
		return
	var value := tile.get_meta("value_label", null) as Label
	if value != null:
		value.text = value_text
	var style := tile.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = Color(accent.r, accent.g, accent.b, 0.72)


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
	var bg := _spaced_box(Color(0.085, 0.105, 0.088, 1.0), COLOR_BORDER_SOFT, 1, 5, 0, 0)
	bg.shadow_color = Color(0.0, 0.0, 0.0, 0.22)
	bg.shadow_size = 2
	bg.shadow_offset = Vector2(0.0, 1.0)
	var fill := _spaced_box(color, color, 0, 5, 0, 0)
	fill.shadow_color = Color(color.r, color.g, color.b, 0.24)
	fill.shadow_size = 2
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


static func restyle_progress_bar(bar: ProgressBar, color: Color) -> void:
	if bar == null:
		return
	var fill := _spaced_box(color, color, 0, 5, 0, 0)
	fill.shadow_color = Color(color.r, color.g, color.b, 0.24)
	fill.shadow_size = 2
	bar.add_theme_stylebox_override("fill", fill)


static func make_field_sheet(kind: String = "paper", margin: int = 18) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperStyleScript.stylebox(kind, margin))
	return panel


static func style_ink_button(button: Button, primary: bool = false) -> void:
	if button == null:
		return
	style_button(button, "ink_primary" if primary else "ink")
	button.add_theme_font_size_override("font_size", FONT_SMALL)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func make_ghost_button(text: String, min_size: Vector2 = Vector2(0.0, 32.0), color: Color = COLOR_BONE) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_ALL
	style_button(button, "ghost")
	button.add_theme_color_override("font_color", color)
	button.add_theme_font_size_override("font_size", FONT_SMALL)
	return button


static func add_backdrop(parent: Control, mode: String = "default") -> void:
	if parent == null:
		return
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.040, 0.034, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.22),
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, 0.34),
	])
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

	var art := CommandBackdropScript.new() as CommandBackdrop
	art.name = "BackdropArt"
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.mode = mode
	parent.add_child(art)
	parent.move_child(glow, art.get_index() + 1)

	var accent := ColorRect.new()
	accent.name = "BackdropAccent"
	accent.color = Color(0.78, 0.66, 0.38, 0.42)
	accent.set_anchors_preset(Control.PRESET_TOP_WIDE)
	accent.offset_bottom = 1.0
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(accent)

	var rail := ColorRect.new()
	rail.name = "BackdropTopRule"
	rail.color = Color(0.0, 0.0, 0.0, 0.30)
	rail.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rail.offset_top = -2.0
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rail)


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

	var logo_frame := PanelContainer.new()
	logo_frame.name = "HeaderLogoFrame"
	logo_frame.custom_minimum_size = Vector2(46.0, 46.0)
	logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := panel_box(Color(0.070, 0.085, 0.072, 0.96), COLOR_BORDER, 1, 7, 5)
	frame_style.border_width_top = 2
	frame_style.border_color = COLOR_BRASS_PALE
	_shadowed(frame_style, 5, 0.28, 2.0)
	logo_frame.add_theme_stylebox_override("panel", frame_style)
	header.add_child(logo_frame)

	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "HeaderLogo"
		logo.texture = logo_tex as Texture2D
		logo.custom_minimum_size = Vector2(36.0, 36.0)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_frame.add_child(logo)
	else:
		var emblem := make_emblem(42.0, COLOR_GOLD, 0.9)
		emblem.name = "HeaderLogo"
		logo_frame.add_child(emblem)

	var title_box := VBoxContainer.new()
	title_box.name = "HeaderTitleBox"
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var eyebrow_label := make_label(eyebrow.to_upper(), FONT_MICRO, Color(0.78, 0.71, 0.47, 1.0), false)
	eyebrow_label.name = "HeaderEyebrow"
	title_box.add_child(eyebrow_label)

	var title := make_display_label(title_text, 30, COLOR_GOLD, false)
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
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(right)

	var rule := make_divider(Color(0.44, 0.39, 0.25, 0.62), 1)
	rule.name = "HeaderRule"
	parent.add_child(rule)
	return {
		"root": header,
		"logo_frame": logo_frame,
		"title_box": title_box,
		"title": title,
		"subtitle": subtitle,
		"right": right,
		"rule": rule,
	}


static func make_footer_button(text: String, variant: String = "secondary", min_size: Vector2 = Vector2(150.0, 38.0)) -> Button:
	return make_button(text, variant, min_size)


static func set_label_color(label: Label, color: Color) -> void:
	if label != null:
		label.add_theme_color_override("font_color", color)


static func play_entrance(control: Control, delay: float = 0.0, duration: float = 0.2) -> void:
	# Headless/tests instantiate screens outside the tree; only animate in-game.
	if control == null or not control.is_inside_tree():
		return
	if reduced_motion_active():
		control.modulate.a = 1.0
		return
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, maxf(0.01, duration)).set_delay(maxf(0.0, delay)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


static func set_button_enabled(button: Button, enabled: bool, tooltip: String = "") -> void:
	if button == null:
		return
	button.disabled = not enabled
	if tooltip != "":
		button.tooltip_text = tooltip


static func request_focus(control: Control) -> void:
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree():
		return
	if control is BaseButton and (control as BaseButton).disabled:
		return
	control.call_deferred("grab_focus")


static func change_scene(owner: Node, path: String) -> bool:
	if owner == null or path == "":
		return false
	if owner.has_method("set_meta"):
		owner.set_meta("last_scene_target", path)
	if not owner.is_inside_tree():
		return false
	var tree := owner.get_tree()
	if tree == null:
		return false
	tree.change_scene_to_file(path)
	return true
