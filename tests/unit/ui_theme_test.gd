extends "res://tests/framework/test_case.gd"

## Headless tests for the shared UI theme/style helpers.


func _bg(button: Button, style_name: String = "normal") -> Color:
	var box := button.get_theme_stylebox(style_name) as StyleBoxFlat
	return box.bg_color if box != null else Color(0, 0, 0, 0)


func test_theme_builds_shared_control_styles() -> void:
	var theme := UITheme.build_theme()
	assert_is_not_null(theme)
	assert_true(theme.get_stylebox("normal", "Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox("hover", "Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox("pressed", "Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox("disabled", "Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox("focus", "Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox("normal", "LineEdit") is StyleBoxFlat)
	assert_true(theme.get_stylebox("focus", "LineEdit") is StyleBoxFlat)
	assert_true(theme.get_stylebox("slider", "HSlider") is StyleBoxFlat)
	assert_true(theme.get_stylebox("fill", "ProgressBar") is StyleBoxFlat)
	assert_eq(theme.get_font_size("font_size", "Button"), UITheme.FONT_BODY)
	assert_eq(theme.get_color("font_color", "Label"), UITheme.COLOR_TEXT)

	var root := Control.new()
	UITheme.apply_theme(root)
	assert_is_not_null(root.theme)
	assert_true(root.theme.get_stylebox("normal", "Button") is StyleBoxFlat)
	root.free()
	UITheme.apply_theme(null)


func test_button_variants_and_card_selection_styles_differ() -> void:
	var primary := Button.new()
	UITheme.style_button(primary, "primary")
	assert_eq(_bg(primary, "normal"), UITheme.COLOR_GOLD)
	assert_eq(primary.get_theme_color("font_color"), UITheme.COLOR_GOLD_DARK)
	assert_ne(_bg(primary, "hover"), _bg(primary, "normal"))
	assert_is_not_null(primary.get_theme_stylebox("disabled"))
	assert_is_not_null(primary.get_theme_stylebox("focus"))

	var secondary := UITheme.make_button("Secondary", "secondary")
	assert_eq(secondary.text, "Secondary")
	assert_ne(_bg(secondary, "normal"), _bg(primary, "normal"))
	assert_eq(secondary.get_theme_font_size("font_size"), UITheme.FONT_BODY)

	var ghost := UITheme.make_button("Ghost", "ghost")
	assert_eq(_bg(ghost, "normal").a, 0.0)
	assert_ne(ghost.get_theme_color("font_color"), primary.get_theme_color("font_color"))

	var danger := UITheme.make_button("Danger", "danger")
	assert_ne(_bg(danger, "normal"), _bg(secondary, "normal"))
	assert_ne(danger.get_theme_color("font_color"), ghost.get_theme_color("font_color"))

	var card := Button.new()
	UITheme.style_card_button(card, true, UITheme.COLOR_INFO)
	var selected_box := card.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(selected_box.border_width_left, 5)
	assert_eq(selected_box.border_color, UITheme.COLOR_INFO)
	assert_eq(card.get_theme_font_size("font_size"), UITheme.FONT_SMALL)

	var card_off := Button.new()
	UITheme.style_card_button(card_off, false, UITheme.COLOR_INFO)
	var normal_box := card_off.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(normal_box.border_width_left, 3)
	assert_ne(normal_box.bg_color, selected_box.bg_color)

	var class_card := Button.new()
	UITheme.style_card_button(class_card, true, UITheme.COLOR_WARNING, true)
	var class_box := class_card.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(class_box.border_width_left, 6)
	assert_eq(class_box.border_color, UITheme.COLOR_WARNING)

	UITheme.style_button(null, "primary")
	UITheme.style_card_button(null, true, UITheme.COLOR_GOLD)
	primary.free()
	secondary.free()
	ghost.free()
	danger.free()
	card.free()
	card_off.free()
	class_card.free()


func test_display_typography_and_subtab_styles() -> void:
	var display := UITheme.make_display_label("JANUS", UITheme.FONT_TITLE, UITheme.COLOR_GOLD, true)
	assert_eq(display.text, "JANUS")
	assert_eq(display.get_theme_font_size("font_size"), UITheme.FONT_TITLE)
	assert_true(display.has_theme_font_override("font"))
	assert_true(display.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART)
	display.free()
	var active := Button.new()
	UITheme.style_button(active, "subtab_active")
	var inactive := Button.new()
	UITheme.style_button(inactive, "subtab")
	assert_ne(_bg(active, "normal"), _bg(inactive, "normal"))
	assert_eq(active.get_theme_font_size("font_size"), UITheme.FONT_SMALL)
	assert_eq(inactive.get_theme_font_size("font_size"), UITheme.FONT_SMALL)
	active.free()
	inactive.free()
	var theme := UITheme.build_theme()
	assert_true(theme.get_stylebox("normal", "OptionButton") is StyleBoxFlat)
	assert_eq(theme.get_font_size("font_size", "OptionButton"), UITheme.FONT_SMALL)


func test_chip_progress_and_label_helpers() -> void:
	var chip := UITheme.make_chip("SECTION 2/3", UITheme.COLOR_SUCCESS)
	assert_true(chip is PanelContainer)
	var chip_label := chip.get_node("ChipLabel") as Label
	assert_eq(chip_label.text, "SECTION 2/3")
	assert_eq(chip_label.get_theme_color("font_color"), UITheme.COLOR_SUCCESS)
	UITheme.set_chip_text(chip, "SECTION 3/3")
	assert_eq(chip_label.text, "SECTION 3/3")
	UITheme.restyle_chip(chip, UITheme.COLOR_DANGER, true)
	assert_eq(chip.get_meta("chip_color"), UITheme.COLOR_DANGER)
	assert_true(bool(chip.get_meta("chip_filled")))
	assert_eq(chip_label.get_theme_color("font_color"), UITheme.COLOR_GOLD_DARK)
	UITheme.set_chip_text(null, "ignored")
	UITheme.restyle_chip(null, UITheme.COLOR_GOLD)
	chip.free()

	var bar := UITheme.make_progress_bar(150.0, 100.0, UITheme.COLOR_GOLD, 10.0)
	assert_eq(bar.max_value, 100.0)
	assert_eq(bar.value, 100.0)
	assert_eq(bar.custom_minimum_size.y, 10.0)
	assert_false(bar.show_percentage)
	bar.free()
	var empty_bar := UITheme.make_progress_bar(-5.0, 0.0)
	assert_eq(empty_bar.max_value, 1.0)
	assert_eq(empty_bar.value, 0.0)
	empty_bar.free()

	var label := UITheme.make_label("Wrapped", UITheme.FONT_TITLE, UITheme.COLOR_GOLD, true)
	assert_eq(label.text, "Wrapped")
	assert_eq(label.get_theme_font_size("font_size"), UITheme.FONT_TITLE)
	assert_eq(label.get_theme_color("font_color"), UITheme.COLOR_GOLD)
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	label.free()
	var section := UITheme.make_section_title("Contracts")
	assert_eq(section.text, "CONTRACTS")
	assert_eq(section.get_theme_font_size("font_size"), UITheme.FONT_HEADING)
	section.free()
	var divider := UITheme.make_divider()
	assert_eq(divider.color, UITheme.COLOR_BORDER_SOFT)
	divider.free()
	for kind in ["panel", "alt", "hero", "status", "card", "banner", "unknown"]:
		var panel := UITheme.make_panel(str(kind), 12)
		assert_true(panel.get_theme_stylebox("panel") is StyleBoxFlat)
		panel.free()


func test_backdrop_margin_and_header_helpers() -> void:
	var root := Control.new()
	UITheme.add_backdrop(root)
	assert_is_not_null(root.get_node_or_null("Backdrop"))
	assert_is_not_null(root.get_node_or_null("BackdropGradient"))
	assert_is_not_null(root.get_node_or_null("BackdropAccent"))
	var margin := UITheme.add_screen_margin(root)
	assert_is_not_null(margin)
	assert_eq(margin.get_theme_constant("margin_left"), UITheme.SCREEN_MARGIN_X)
	assert_eq(margin.get_theme_constant("margin_top"), UITheme.SCREEN_MARGIN_Y)
	var body := VBoxContainer.new()
	margin.add_child(body)
	var header := UITheme.build_header(body, "Command Post", "Hub / Roster", "Roster subtitle")
	assert_is_not_null(header.get("root"))
	assert_is_not_null(header.get("title"))
	assert_eq((header.get("title") as Label).text, "Hub / Roster")
	assert_is_not_null(header.get("right"))
	assert_eq((header.get("subtitle") as Label).text, "Roster subtitle")
	var plain := UITheme.build_header(body, "Eyebrow", "Plain Title")
	assert_is_null(plain.get("subtitle"))
	assert_eq((plain.get("title") as Label).text, "Plain Title")
	root.free()


func test_color_helpers_and_footer_button() -> void:
	assert_ne(UITheme.COLOR_KHAKI, UITheme.COLOR_FELDGRAU)
	assert_ne(IdentityRules.side_accent("british_commonwealth"), IdentityRules.side_accent("german_empire"))
	assert_eq(IdentityRules.side_accent("british_commonwealth"), IdentityRules.SIDE_ACCENTS["british_commonwealth"])
	assert_ne(UITheme.COLOR_FOCUS, UITheme.COLOR_GOLD_DARK)
	var footer := UITheme.make_footer_button("Return", "primary", Vector2(160.0, 40.0))
	assert_eq(footer.text, "Return")
	assert_eq(footer.custom_minimum_size, Vector2(160.0, 40.0))
	assert_eq(_bg(footer, "normal"), UITheme.COLOR_GOLD)
	footer.free()
	var label := UITheme.make_label("x")
	UITheme.set_label_color(label, UITheme.COLOR_DANGER)
	assert_eq(label.get_theme_color("font_color"), UITheme.COLOR_DANGER)
	UITheme.set_label_color(null, UITheme.COLOR_DANGER)
	label.free()


func test_contrast_ratio_helper_and_accessible_text_tokens() -> void:
	# WCAG contrast ratio is deterministic and symmetric.
	assert_in_delta(UITheme.contrast_ratio(Color.WHITE, Color.BLACK), 21.0, 0.001)
	assert_eq(UITheme.contrast_ratio(UITheme.COLOR_TEXT, UITheme.COLOR_BG), UITheme.contrast_ratio(UITheme.COLOR_BG, UITheme.COLOR_TEXT))
	assert_greater_equal(UITheme.contrast_ratio(Color(0.0, 0.0, 0.0, 1.0), Color(1.0, 1.0, 1.0, 1.0)), 21.0 - 0.001)
	# Readable text layers meet WCAG AA (>= 4.5:1) on the darkest panel surfaces
	# (small secondary/dim text included).
	assert_greater_equal(UITheme.contrast_ratio(UITheme.COLOR_TEXT, UITheme.COLOR_BG), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(UITheme.COLOR_MUTED, UITheme.COLOR_PANEL), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(UITheme.COLOR_MUTED, UITheme.COLOR_CARD), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(UITheme.COLOR_DIM, UITheme.COLOR_PANEL), 4.5)
	assert_greater_equal(UITheme.contrast_ratio(UITheme.COLOR_DIM, UITheme.COLOR_BG), 4.5)
	# Dim stays distinctly dimmer than muted so text hierarchy is preserved.
	assert_less(UITheme.relative_luminance(UITheme.COLOR_DIM), UITheme.relative_luminance(UITheme.COLOR_MUTED))
