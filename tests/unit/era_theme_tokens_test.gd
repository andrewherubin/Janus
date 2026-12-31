extends "res://tests/framework/test_case.gd"

## EraThemeTokens helper tests: WW1 + synthetic era profiles produce complete
## distinct palettes/fonts/glyphs/labels; missing or invalid tokens fall back
## to neutral defaults; Theme application sets shared control typography.

const EraRegistryScript = preload("res://game/src/rules/era_registry.gd")
const EraThemeTokensScript = preload("res://game/src/ui/era_theme_tokens.gd")
const EraProfileScript = preload("res://game/src/rules/era_profile.gd")
const SYNTHETIC_PATH := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"


func test_production_theme_tokens_are_complete_and_expose_palette_fonts_glyphs_labels() -> void:
	var registry: EraRegistry = EraRegistryScript.from_path()
	var tokens: EraThemeTokens = registry.theme_for("ww1")
	assert_true(tokens.is_complete(), "WW1 theme tokens should be complete: %s" % str(tokens.missing_tokens))
	assert_true(tokens.missing_tokens.is_empty())
	assert_eq(tokens.theme_id, "ww1_operations_table")
	assert_eq(tokens.backdrop, "trench_operations_table")
	assert_eq(tokens.emblem, "operations_compass")
	assert_eq(tokens.map_renderer, "trench_sector")
	assert_eq(tokens.era_badge, "SOMME 1916")
	assert_eq(tokens.audio_bed, "ww1_front_ambience")
	assert_eq(tokens.color("gold"), Color("#E6C773"))
	assert_eq(tokens.color("khaki"), Color("#AD8C4A"))
	assert_eq(tokens.color("feldgrau"), Color("#708782"))
	assert_eq(tokens.color("missing_token", Color(0.1, 0.2, 0.3, 1.0)), Color(0.1, 0.2, 0.3, 1.0))
	assert_eq(tokens.font_size("display"), 34)
	assert_eq(tokens.font_size("body"), 15)
	assert_eq(tokens.font_size("missing_font", 17), 17)
	assert_eq(tokens.glyph("company"), "compass")
	assert_eq(tokens.glyph("contract"), "contracts")
	assert_eq(tokens.glyph("missing_glyph", "dot"), "dot")
	assert_eq(tokens.label_text("title"), "JANUS COMPANY")
	assert_eq(tokens.label_text("era_label"), "World War I")
	assert_eq(tokens.label_text("missing_label", "fallback"), "fallback")
	assert_eq(tokens.label_tags("boot_tags"), ["SOMME 1916", "ANCRE FRONT", "PERMADEATH", "LOCAL SAVES"] as Array[String])
	assert_eq(tokens.label_tags("missing_tags"), [] as Array[String])
	for key in EraProfileScript.REQUIRED_COLOR_TOKENS:
		assert_true(tokens.palette.has(key), "palette missing %s" % key)
	for key in EraProfileScript.REQUIRED_FONT_TOKENS:
		assert_true(tokens.fonts.has(key), "fonts missing %s" % key)
	for key in EraProfileScript.REQUIRED_GLYPH_TOKENS:
		assert_true(tokens.glyphs.has(key), "glyphs missing %s" % key)


func test_synthetic_era_theme_tokens_are_distinct_from_ww1() -> void:
	var production: EraRegistry = EraRegistryScript.from_path()
	var synthetic: EraRegistry = EraRegistryScript.from_path(SYNTHETIC_PATH)
	var ww1_tokens: EraThemeTokens = production.theme_for("ww1")
	var test_tokens: EraThemeTokens = synthetic.theme_for("test_1918_front")
	assert_true(test_tokens.is_complete(), "synthetic tokens should be complete: %s" % str(test_tokens.missing_tokens))
	assert_ne(test_tokens.theme_id, ww1_tokens.theme_id)
	assert_ne(test_tokens.backdrop, ww1_tokens.backdrop)
	assert_ne(test_tokens.emblem, ww1_tokens.emblem)
	assert_ne(test_tokens.map_renderer, ww1_tokens.map_renderer)
	assert_ne(test_tokens.era_badge, ww1_tokens.era_badge)
	assert_ne(test_tokens.audio_bed, ww1_tokens.audio_bed)
	assert_ne(test_tokens.color("bg"), ww1_tokens.color("bg"))
	assert_ne(test_tokens.color("gold"), ww1_tokens.color("gold"))
	assert_ne(test_tokens.font_size("display"), ww1_tokens.font_size("display"))
	assert_ne(test_tokens.glyph("contract"), ww1_tokens.glyph("contract"))
	assert_ne(test_tokens.label_text("title"), ww1_tokens.label_text("title"))
	assert_eq(test_tokens.color("bg"), Color("#101820"))
	assert_eq(test_tokens.font_size("display"), 30)
	assert_eq(test_tokens.glyph("contract"), "map")
	assert_eq(test_tokens.label_text("title"), "TEST COMMAND POST")
	assert_eq(test_tokens.label_text("date_label"), "NOVEMBER 1918")
	assert_eq(test_tokens.label_tags("boot_tags"), ["TEST ERA", "SYNTHETIC", "FIXTURE ONLY"] as Array[String])


func test_missing_or_invalid_tokens_fall_back_and_record_gaps() -> void:
	var empty: EraThemeTokens = EraThemeTokensScript.from_theme({}, {})
	assert_false(empty.is_complete())
	assert_eq(empty.theme_id, "neutral")
	for key in EraProfileScript.REQUIRED_COLOR_TOKENS:
		assert_true(empty.palette.has(key), "fallback palette missing %s" % key)
	for key in EraProfileScript.REQUIRED_FONT_TOKENS:
		assert_true(empty.fonts.has(key), "fallback fonts missing %s" % key)
	for key in EraProfileScript.REQUIRED_GLYPH_TOKENS:
		assert_true(empty.glyphs.has(key), "fallback glyphs missing %s" % key)
	assert_true(empty.missing_tokens.has("color:bg"))
	assert_true(empty.missing_tokens.has("font:body"))
	assert_true(empty.missing_tokens.has("glyph:contract"))
	assert_true(empty.missing_tokens.has("theme:id"))
	assert_true(empty.missing_tokens.has("theme:backdrop"))
	assert_true(empty.missing_tokens.has("theme:emblem"))
	assert_true(empty.missing_tokens.has("theme:map_renderer"))
	assert_true(empty.missing_tokens.has("theme:era_badge"))
	assert_true(empty.missing_tokens.has("theme:audio_bed"))
	assert_eq(empty.color("gold"), EraThemeTokensScript.DEFAULT_COLORS["gold"])
	assert_eq(empty.font_size("body"), 14)
	assert_eq(empty.glyph("mission"), "target")
	assert_eq(empty.label_text("title", "Fallback Title"), "Fallback Title")
	assert_eq(empty.label_tags("boot_tags"), [] as Array[String])
	assert_eq(empty.label_text("era_label"), "")

	var partial_theme := {
		"id": "partial_theme",
		"backdrop": "custom_table",
		"emblem": "custom_compass",
		"map_renderer": "custom_map",
		"era_badge": "PARTIAL",
		"audio_bed": "partial_bed",
		"tokens": {
			"bg": "#123456",
			"gold": "not-a-color",
			"custom_accent": "#ABCDEF",
			"custom_invalid": "nope",
		},
		"fonts": {
			"display": 28.0,
			"body": 0,
			"small": -2,
			"micro": "12",
		},
		"glyphs": {
			"company": "shield",
			"contract": 42,
		},
	}
	var partial: EraThemeTokens = EraThemeTokensScript.from_theme(partial_theme, {
		"title": "PARTIAL TITLE",
		"era_label": 123,
		"boot_tags": "not-an-array",
	})
	assert_false(partial.is_complete())
	assert_eq(partial.theme_id, "partial_theme")
	assert_eq(partial.backdrop, "custom_table")
	assert_eq(partial.color("bg"), Color("#123456"))
	assert_eq(partial.color("gold"), EraThemeTokensScript.DEFAULT_COLORS["gold"])
	assert_eq(partial.color("custom_accent"), Color("#ABCDEF"))
	assert_false(partial.palette.has("custom_invalid"))
	assert_true(partial.missing_tokens.has("color:gold"))
	assert_eq(partial.font_size("display"), 28)
	assert_eq(partial.font_size("body"), int(EraThemeTokensScript.DEFAULT_FONTS["body"]))
	assert_eq(partial.font_size("small"), int(EraThemeTokensScript.DEFAULT_FONTS["small"]))
	assert_eq(partial.font_size("micro"), int(EraThemeTokensScript.DEFAULT_FONTS["micro"]))
	assert_true(partial.missing_tokens.has("font:body"))
	assert_eq(partial.glyph("company"), "shield")
	assert_eq(partial.glyph("contract"), str(EraThemeTokensScript.DEFAULT_GLYPHS["contract"]))
	assert_eq(partial.label_text("title"), "PARTIAL TITLE")
	assert_eq(partial.label_text("era_label", "fallback"), "fallback")
	assert_eq(partial.label_tags("boot_tags"), [] as Array[String])

	var malformed_theme: EraThemeTokens = EraThemeTokensScript.from_theme({
		"id": "",
		"backdrop": "",
		"tokens": [],
		"fonts": "nope",
		"glyphs": [],
	})
	assert_false(malformed_theme.is_complete())
	assert_eq(malformed_theme.theme_id, "neutral")
	assert_eq(malformed_theme.backdrop, "minimal")
	assert_true(malformed_theme.missing_tokens.has("theme:backdrop"))

	var null_profile: EraThemeTokens = EraThemeTokensScript.from_era_profile(null)
	assert_false(null_profile.is_complete())
	assert_eq(null_profile.color("bg"), EraThemeTokensScript.DEFAULT_COLORS["bg"])


func test_theme_application_sets_shared_control_tokens() -> void:
	var registry: EraRegistry = EraRegistryScript.from_path()
	var tokens: EraThemeTokens = registry.theme_for("ww1")
	var built: Theme = tokens.build_theme()
	assert_is_not_null(built)
	assert_eq(built.default_font_size, 15)
	assert_eq(built.get_font_size("font_size", "Label"), 15)
	assert_eq(built.get_font_size("font_size", "Button"), 15)
	assert_eq(built.get_font_size("font_size", "LineEdit"), 15)
	assert_eq(built.get_font_size("font_size", "TooltipLabel"), 13)
	assert_eq(built.get_color("font_color", "Label"), tokens.color("text"))
	assert_eq(built.get_color("font_hover_color", "Button"), tokens.color("gold_bright"))
	assert_eq(built.get_color("font_disabled_color", "Button"), tokens.color("dim"))
	assert_eq(built.get_color("caret_color", "LineEdit"), tokens.color("gold"))
	assert_eq(built.get_color("font_placeholder_color", "LineEdit"), tokens.color("dim"))
	assert_eq(built.get_color("font_color", "TooltipLabel"), tokens.color("text"))
	var existing: Theme = Theme.new()
	var applied: Theme = tokens.apply_to_theme(existing)
	assert_eq(applied, existing)
	assert_eq(existing.default_font_size, 15)
	var synthetic_tokens: EraThemeTokens = EraRegistryScript.from_path(SYNTHETIC_PATH).theme_for("test_1918_front")
	var synthetic_theme: Theme = synthetic_tokens.build_theme()
	assert_eq(synthetic_theme.default_font_size, 14)
	assert_eq(synthetic_theme.get_color("font_color", "Label"), synthetic_tokens.color("text"))
	assert_ne(synthetic_theme.get_color("font_color", "Label"), built.get_color("font_color", "Label"))

	assert_eq(EraThemeTokensScript.parse_hex_color("#ABCDEF"), Color("#ABCDEF"))
	assert_eq(EraThemeTokensScript.parse_hex_color("bad", Color(0.25, 0.5, 0.75, 1.0)), Color(0.25, 0.5, 0.75, 1.0))
	assert_eq(EraThemeTokensScript.parse_hex_color(123), Color(0.6, 0.6, 0.6, 1.0))


func test_production_text_tokens_meet_wcag_aa_on_panel() -> void:
	var tokens: EraThemeTokens = EraRegistryScript.from_path().theme_for("ww1")
	var panel: Color = tokens.color("panel")
	assert_greater_equal(UITheme.contrast_ratio(tokens.color("text"), panel), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(tokens.color("muted"), panel), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(tokens.color("dim"), panel), 4.5)
