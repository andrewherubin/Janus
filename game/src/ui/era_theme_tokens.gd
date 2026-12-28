class_name EraThemeTokens
extends RefCounted

## Generic, data-driven UI tokens for the shared Janus shell. Shared screens
## read colors/fonts/glyphs/labels from this helper instead of hardcoding an
## era; missing or invalid tokens fall back to a neutral palette and are
## recorded in `missing_tokens` for validation/tests.

const EraProfileScript = preload("res://game/src/rules/era_profile.gd")

const DEFAULT_COLORS: Dictionary = {
	"bg": Color(0.050, 0.055, 0.060, 1.0),
	"bg_deep": Color(0.030, 0.035, 0.040, 1.0),
	"panel": Color(0.090, 0.100, 0.110, 1.0),
	"panel_alt": Color(0.070, 0.080, 0.090, 1.0),
	"card": Color(0.120, 0.130, 0.150, 1.0),
	"card_hover": Color(0.160, 0.180, 0.200, 1.0),
	"card_selected": Color(0.200, 0.220, 0.240, 1.0),
	"border": Color(0.320, 0.350, 0.380, 1.0),
	"border_soft": Color(0.200, 0.220, 0.240, 1.0),
	"border_strong": Color(0.550, 0.580, 0.600, 1.0),
	"gold": Color(0.850, 0.800, 0.600, 1.0),
	"gold_bright": Color(0.950, 0.900, 0.720, 1.0),
	"gold_dark": Color(0.100, 0.090, 0.060, 1.0),
	"brass_pale": Color(0.720, 0.700, 0.580, 1.0),
	"brass_deep": Color(0.220, 0.200, 0.140, 1.0),
	"olive": Color(0.200, 0.240, 0.180, 1.0),
	"olive_deep": Color(0.120, 0.140, 0.100, 1.0),
	"paper": Color(0.820, 0.800, 0.720, 1.0),
	"rust": Color(0.680, 0.450, 0.300, 1.0),
	"mud": Color(0.280, 0.250, 0.200, 1.0),
	"khaki": Color(0.620, 0.550, 0.380, 1.0),
	"feldgrau": Color(0.450, 0.500, 0.480, 1.0),
	"text": Color(0.900, 0.910, 0.880, 1.0),
	"muted": Color(0.660, 0.690, 0.640, 1.0),
	"dim": Color(0.460, 0.490, 0.460, 1.0),
	"success": Color(0.580, 0.820, 0.600, 1.0),
	"warning": Color(0.900, 0.780, 0.420, 1.0),
	"danger": Color(0.900, 0.480, 0.420, 1.0),
	"info": Color(0.550, 0.750, 0.860, 1.0),
	"focus": Color(0.950, 0.900, 0.720, 1.0),
}
const DEFAULT_FONTS: Dictionary = {
	"display": 30,
	"title": 24,
	"heading": 18,
	"body": 14,
	"small": 12,
	"micro": 10,
}
const DEFAULT_GLYPHS: Dictionary = {
	"company": "compass",
	"contract": "contracts",
	"roster": "mercenaries",
	"recruit": "plus",
	"kit": "crate",
	"mission": "target",
	"briefing": "manual",
	"victory": "check",
	"defeat": "cross",
	"casualty": "medic",
	"extract": "extract",
	"lobby": "signal",
	"loading": "rotate",
	"backdrop": "map",
}
const REQUIRED_STRING_TOKENS: Array[String] = ["backdrop", "emblem", "map_renderer", "era_badge", "audio_bed"]
const STRING_TOKEN_DEFAULTS: Dictionary = {
	"backdrop": "minimal",
	"emblem": "compass",
	"map_renderer": "grid",
	"era_badge": "ERA",
	"audio_bed": "neutral_ambience",
}

var theme_id: String = "neutral"
var backdrop: String = "minimal"
var emblem: String = "compass"
var map_renderer: String = "grid"
var era_badge: String = "ERA"
var audio_bed: String = "neutral_ambience"
var palette: Dictionary = {}
var fonts: Dictionary = {}
var glyphs: Dictionary = {}
var labels: Dictionary = {}
var missing_tokens: Array[String] = []


static func parse_hex_color(value: Variant, fallback: Color = Color(0.6, 0.6, 0.6, 1.0)) -> Color:
	if not EraProfileScript.is_hex_color(value):
		return fallback
	return Color(str(value))


static func _whole_positive_int(value: Variant) -> int:
	if typeof(value) == TYPE_INT:
		return int(value) if int(value) > 0 else -1
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if is_finite(number) and number == floorf(number) and int(number) > 0:
			return int(number)
	return -1


static func from_theme(theme: Dictionary = {}, label_tokens: Dictionary = {}) -> EraThemeTokens:
	var tokens := EraThemeTokens.new()
	var raw_tokens: Variant = theme.get("tokens", {})
	var token_map: Dictionary = raw_tokens if typeof(raw_tokens) == TYPE_DICTIONARY else {}
	for key in DEFAULT_COLORS.keys():
		var token_name := str(key)
		var raw: Variant = token_map.get(token_name, null)
		if EraProfileScript.is_hex_color(raw):
			tokens.palette[token_name] = Color(str(raw))
		else:
			tokens.palette[token_name] = DEFAULT_COLORS[key]
			tokens.missing_tokens.append("color:%s" % token_name)
	var raw_extra: Variant = theme.get("tokens", {})
	if typeof(raw_extra) == TYPE_DICTIONARY:
		for key in (raw_extra as Dictionary).keys():
			var extra_name := str(key)
			if tokens.palette.has(extra_name):
				continue
			var extra_value: Variant = (raw_extra as Dictionary)[key]
			if EraProfileScript.is_hex_color(extra_value):
				tokens.palette[extra_name] = Color(str(extra_value))
	var raw_fonts: Variant = theme.get("fonts", {})
	var font_map: Dictionary = raw_fonts if typeof(raw_fonts) == TYPE_DICTIONARY else {}
	for key in DEFAULT_FONTS.keys():
		var font_name := str(key)
		var size := _whole_positive_int(font_map.get(font_name, null))
		if size > 0:
			tokens.fonts[font_name] = size
		else:
			tokens.fonts[font_name] = int(DEFAULT_FONTS[key])
			tokens.missing_tokens.append("font:%s" % font_name)
	var raw_glyphs: Variant = theme.get("glyphs", {})
	var glyph_map: Dictionary = raw_glyphs if typeof(raw_glyphs) == TYPE_DICTIONARY else {}
	for key in DEFAULT_GLYPHS.keys():
		var glyph_key := str(key)
		var raw_glyph: Variant = glyph_map.get(glyph_key, null)
		if EraProfileScript.is_non_empty_string(raw_glyph):
			tokens.glyphs[glyph_key] = str(raw_glyph).strip_edges()
		else:
			tokens.glyphs[glyph_key] = str(DEFAULT_GLYPHS[key])
			tokens.missing_tokens.append("glyph:%s" % glyph_key)
	var raw_id: Variant = theme.get("id", null)
	if EraProfileScript.is_non_empty_string(raw_id):
		tokens.theme_id = str(raw_id).strip_edges()
	else:
		tokens.missing_tokens.append("theme:id")
	for key in REQUIRED_STRING_TOKENS:
		var raw_value: Variant = theme.get(key, null)
		if EraProfileScript.is_non_empty_string(raw_value):
			tokens.set(key, str(raw_value).strip_edges())
		else:
			tokens.set(key, str(STRING_TOKEN_DEFAULTS[key]))
			tokens.missing_tokens.append("theme:%s" % key)
	tokens.labels = label_tokens.duplicate(true)
	return tokens


static func from_era_profile(profile: Variant) -> EraThemeTokens:
	if profile == null:
		return from_theme({}, {})
	var theme_data: Dictionary = {}
	if profile.has_method("theme"):
		theme_data = profile.theme()
	var label_data: Dictionary = {}
	if profile.has_method("copy_tokens"):
		label_data = profile.copy_tokens()
	return from_theme(theme_data, label_data)


func is_complete() -> bool:
	return missing_tokens.is_empty()


func color(token_name: String, fallback: Color = Color(0.6, 0.6, 0.6, 1.0)) -> Color:
	return palette.get(token_name, fallback) as Color


func font_size(token_name: String, fallback: int = 14) -> int:
	return int(fonts.get(token_name, fallback))


func glyph(semantic_key: String, fallback: String = "dot") -> String:
	return str(glyphs.get(semantic_key, fallback))


func label_text(key: String, fallback: String = "") -> String:
	var value: Variant = labels.get(key, fallback)
	if typeof(value) == TYPE_STRING:
		return str(value)
	return fallback


func label_tags(key: String) -> Array[String]:
	var out: Array[String] = []
	var value: Variant = labels.get(key, [])
	if typeof(value) == TYPE_ARRAY:
		for item in (value as Array):
			out.append(str(item))
	return out


func apply_to_theme(target: Theme) -> Theme:
	var target_theme: Theme = target if target != null else Theme.new()
	target_theme.default_font_size = font_size("body", 14)
	target_theme.set_font_size("font_size", "Label", font_size("body", 14))
	target_theme.set_color("font_color", "Label", color("text"))
	target_theme.set_font_size("font_size", "Button", font_size("body", 14))
	target_theme.set_color("font_color", "Button", color("text"))
	target_theme.set_color("font_hover_color", "Button", color("gold_bright"))
	target_theme.set_color("font_pressed_color", "Button", color("gold_bright"))
	target_theme.set_color("font_focus_color", "Button", color("gold_bright"))
	target_theme.set_color("font_disabled_color", "Button", color("dim"))
	target_theme.set_font_size("font_size", "LineEdit", font_size("body", 14))
	target_theme.set_color("font_color", "LineEdit", color("text"))
	target_theme.set_color("font_placeholder_color", "LineEdit", color("dim"))
	target_theme.set_color("caret_color", "LineEdit", color("gold"))
	target_theme.set_font_size("font_size", "TooltipLabel", font_size("small", 12))
	target_theme.set_color("font_color", "TooltipLabel", color("text"))
	return target_theme


func build_theme() -> Theme:
	return apply_to_theme(Theme.new())
