extends Control

## Main menu / boot screen: atmospheric command-post title composition with a
## large operative showroom, compact icon menu and a quiet bottom-left updater.

const UpdaterLauncher = preload("res://game/src/ui/updater_launcher.gd")
const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const ShowroomScript = preload("res://game/src/ui/mercenary_showroom.gd")

const UPDATE_START_TIMEOUT_MS := 45000
const UPDATE_STALL_TIMEOUT_MS := 600000
const CHECK_TIMEOUT_MS := 60000
const UPDATE_POLL_INTERVAL := 0.5
const CHECK_POLL_INTERVAL := 0.25
const RELAUNCH_DELAY_SEC := 1.2
const TAG_GLYPHS: Array = ["trench", "clock", "skull", "shield"]

var _version_label: Label
var _status_label: Label
var _update_progress: ProgressBar
var _check_button: Button
var _update_button: Button
var _update_running := false
var _update_status_file := ""
var _update_run_id := ""
var _update_started_ms := 0
var _update_last_status_ms := 0
var _update_acknowledged := false
var _update_last_status_text := ""
var _update_poll := 0.0
var _update_available := false
var _checking := false
var _check_status_file := ""
var _check_run_id := ""
var _check_started_ms := 0
var _check_poll := 0.0
var _onboarding_overlay = null


func _ready() -> void:
	print("Janus foundation booted.")
	_ensure_imported_models()
	_build_ui()
	_version_label.text = "v%s" % _local_version()
	_status_label.text = "Not checked"
	_refresh_legacy_launcher_once()
	UITheme.request_focus(find_child("PlayButton", true, false) as Control)
	_maybe_show_first_run_onboarding()


func _ensure_imported_models() -> void:
	# Fresh installs and installs updated by an older updater may not have run
	# Godot's import step after new OBJ/MTL assets arrived. Import them once.
	var sentinel := "res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb"
	if ResourceLoader.exists(sentinel):
		return
	if not OS.has_feature("editor"):
		return
	var project_root := ProjectSettings.globalize_path("res://")
	if project_root == "":
		return
	print("Preparing 3D assets for first launch...")
	var output: Array = []
	var args := ["--headless", "--path", project_root, "--import", "--quit"]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	if code != 0:
		push_warning("3D asset import failed (exit %d); using fallback visuals." % code)
		return
	if not ResourceLoader.exists(sentinel):
		push_warning("3D assets still unavailable after import; using fallback visuals.")


func _add_text_shadow(label: Label, strength: float = 0.55) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, strength))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 2)


func _make_menu_button(label_text: String, glyph_name: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = label_text
	button.name = "BootMenuButton"
	button.custom_minimum_size = Vector2(230.0, 44.0 if primary else 36.0)
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 18 if primary else 14)
	if primary:
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.745, 0.615, 0.345, 0.96)
		normal.border_color = Color(0.93, 0.82, 0.56, 0.92)
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(1)
		normal.content_margin_left = 48.0
		normal.content_margin_right = 14.0
		normal.content_margin_top = 8.0
		normal.content_margin_bottom = 8.0
		normal.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		normal.shadow_size = 5
		normal.shadow_offset = Vector2(0.0, 2.0)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.84, 0.71, 0.42, 1.0)
		hover.border_color = Color(1.0, 0.93, 0.72, 1.0)
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = Color(0.62, 0.50, 0.27, 1.0)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("disabled", normal)
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		focus.border_color = Color(1.0, 0.88, 0.56, 1.0)
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(2)
		focus.expand_margin_left = 2.0
		focus.expand_margin_right = 2.0
		focus.expand_margin_top = 2.0
		focus.expand_margin_bottom = 2.0
		button.add_theme_stylebox_override("focus", focus)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Color(0.085, 0.075, 0.045, 1.0))
		UITheme.add_button_glyph(button, glyph_name, Color(0.10, 0.085, 0.045, 1.0), 17.0, 17.0)
	else:
		UITheme.style_button(button, "ghost")
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		normal.border_width_bottom = 1
		normal.border_color = Color(0.72, 0.65, 0.46, 0.16)
		normal.content_margin_left = 42.0
		normal.content_margin_right = 8.0
		normal.content_margin_top = 6.0
		normal.content_margin_bottom = 6.0
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.20, 0.17, 0.10, 0.34)
		hover.border_color = Color(0.82, 0.70, 0.42, 0.65)
		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = Color(0.16, 0.13, 0.08, 0.48)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("disabled", normal)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, UITheme.COLOR_BONE)
		UITheme.add_button_glyph(button, glyph_name, UITheme.COLOR_BRASS_PALE, 15.0, 13.0)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self, "boot")
	var margin := UITheme.add_screen_margin(self)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 22)

	var root := VBoxContainer.new()
	root.name = "BootLayout"
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 0)
	margin.add_child(root)
	var era := GameState.active_era_id()

	# Minimal top masthead — no boxed chrome.
	var top := HBoxContainer.new()
	top.name = "BootMasthead"
	top.add_theme_constant_override("separation", 11)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(top)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "BootLogo"
		logo.texture = logo_tex as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(46.0, 46.0)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(logo)
	else:
		var fallback_emblem := UITheme.make_emblem(44.0, UITheme.COLOR_BRASS_GLOW, 0.92)
		fallback_emblem.name = "BootLogo"
		top.add_child(fallback_emblem)
	var mast_text := VBoxContainer.new()
	mast_text.add_theme_constant_override("separation", 0)
	mast_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mast_text)
	var eyebrow := UITheme.make_label(StoryCopy.COMPANY_KICKER, 11, UITheme.COLOR_BRASS_PALE, false)
	eyebrow.name = "BootEyebrow"
	mast_text.add_child(eyebrow)
	var mast_title := UITheme.make_display_label(EraContext.copy(era, "company_name", "JANUS COMPANY"), 20, UITheme.COLOR_BONE, false)
	mast_title.name = "BootMastTitle"
	_add_text_shadow(mast_title, 0.45)
	mast_text.add_child(mast_title)
	var era_stamp := UITheme.make_label(CompanyDisplay.era_summary_line(era), 10, Color(0.82, 0.84, 0.78, 0.78), false)
	era_stamp.name = "BootEraStamp"
	era_stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_text_shadow(era_stamp, 0.50)
	top.add_child(era_stamp)

	var body := HBoxContainer.new()
	body.name = "BootBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.name = "BootBrandColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var top_air := Control.new()
	top_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_air.size_flags_stretch_ratio = 0.72
	left.add_child(top_air)

	var title_kicker := UITheme.make_label("SOMME 1916  ·  THE ANCRE  ·  CONTRACTED COMPANY", 11, UITheme.COLOR_BRASS_GLOW, false)
	title_kicker.name = "BootTitleKicker"
	_add_text_shadow(title_kicker, 0.55)
	left.add_child(title_kicker)
	var title := UITheme.make_display_label("JANUS", 108, Color(0.945, 0.895, 0.760, 1.0), false)
	title.name = "BootTitle"
	_add_text_shadow(title, 0.60)
	left.add_child(title)
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 10)
	left.add_child(rule_row)
	var rule_line := ColorRect.new()
	rule_line.color = Color(0.82, 0.70, 0.42, 0.78)
	rule_line.custom_minimum_size = Vector2(86.0, 2.0)
	rule_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule_row.add_child(rule_line)
	var tagline := UITheme.make_label(EraContext.copy(era, "tagline", StoryCopy.BOOT_SUBTITLE), 18, UITheme.COLOR_BONE, true)
	tagline.name = "BootTagline"
	tagline.custom_minimum_size = Vector2(0.0, 0.0)
	tagline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_text_shadow(tagline, 0.55)
	rule_row.add_child(tagline)

	var description := UITheme.make_label(EraContext.copy(era, "boot_description", StoryCopy.BOOT_DESCRIPTION), 13, Color(0.835, 0.855, 0.800, 0.90), true)
	description.name = "BootDescription"
	description.custom_minimum_size = Vector2(0.0, 0.0)
	description.add_theme_constant_override("line_spacing", 2)
	_add_text_shadow(description, 0.52)
	left.add_child(description)

	var tags := HBoxContainer.new()
	tags.name = "BootTags"
	tags.add_theme_constant_override("separation", 10)
	left.add_child(tags)
	for i in range(StoryCopy.BOOT_TAGS.size()):
		var tag_text := str(StoryCopy.BOOT_TAGS[i])
		var badge := HBoxContainer.new()
		badge.name = "BootTag_%s" % tag_text.to_lower().replace(" ", "_")
		badge.tooltip_text = tag_text
		badge.add_theme_constant_override("separation", 5)
		var glyph := UITheme.make_glyph(
			str(TAG_GLYPHS[i % TAG_GLYPHS.size()]),
			13.0,
			UITheme.COLOR_BRASS_PALE,
			0.88
		)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_child(glyph)
		var tag_label := UITheme.make_label(tag_text.to_upper(), 10, Color(0.82, 0.80, 0.70, 0.92), false)
		tag_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_add_text_shadow(tag_label, 0.45)
		badge.add_child(tag_label)
		tags.add_child(badge)

	var mid_air := Control.new()
	mid_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_air.size_flags_stretch_ratio = 0.55
	left.add_child(mid_air)

	# Muster line: typographic only, no character thumbnails.
	var active_merc: MercenaryData = GameState.get_active_merc()
	var muster_row := HBoxContainer.new()
	muster_row.name = "BootMusterLine"
	muster_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	muster_row.add_theme_constant_override("separation", 12)
	left.add_child(muster_row)
	var muster_rail := ColorRect.new()
	muster_rail.color = Color(0.80, 0.68, 0.40, 0.66)
	muster_rail.custom_minimum_size = Vector2(2.0, 46.0)
	muster_rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	muster_row.add_child(muster_rail)
	var muster_col := VBoxContainer.new()
	muster_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	muster_col.add_theme_constant_override("separation", 1)
	muster_row.add_child(muster_col)
	if active_merc != null:
		var person := GameState.get_merc_dict(active_merc.merc_uuid)
		var origin_raw: Variant = person.get("origin", {})
		var origin_label := str((origin_raw as Dictionary).get("label", "")) if typeof(origin_raw) == TYPE_DICTIONARY else ""
		var muster_kicker := UITheme.make_label("ON THE MUSTER", 10, UITheme.COLOR_BRASS_PALE, false)
		_add_text_shadow(muster_kicker, 0.50)
		muster_col.add_child(muster_kicker)
		var op_summary := UITheme.make_label("%s  ·  %s  ·  %s  ·  %s" % [
			active_merc.display_name(), origin_label,
			CompanyDisplay.signature_label(person), CompanyDisplay.fit_text(person),
		], 14, UITheme.COLOR_BONE, true)
		op_summary.name = "BootOperativeSummary"
		_add_text_shadow(op_summary, 0.55)
		muster_col.add_child(op_summary)
	else:
		var none_kicker := UITheme.make_label("ON THE MUSTER", 10, UITheme.COLOR_BRASS_PALE, false)
		muster_col.add_child(none_kicker)
		var op_summary := UITheme.make_label("NO MERCENARY MUSTERED  ·  OPEN THE COMPANY LEDGER TO DRAFT A VOLUNTEER", 13, UITheme.COLOR_BONE, true)
		op_summary.name = "BootOperativeSummary"
		_add_text_shadow(op_summary, 0.50)
		muster_col.add_child(op_summary)

	var bottom_air := Control.new()
	bottom_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_air.size_flags_stretch_ratio = 0.20
	left.add_child(bottom_air)

	# Quiet updater strip integrated at bottom-left.
	var meta_v := VBoxContainer.new()
	meta_v.name = "UpdaterPanel"
	meta_v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	meta_v.add_theme_constant_override("separation", 3)
	left.add_child(meta_v)
	var meta_top := HBoxContainer.new()
	meta_top.add_theme_constant_override("separation", 8)
	meta_v.add_child(meta_top)
	var update_glyph := UITheme.make_glyph("signal", 12.0, Color(0.75, 0.78, 0.72, 0.8), 0.9)
	update_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_top.add_child(update_glyph)
	_version_label = UITheme.make_label("", 10, Color(0.78, 0.80, 0.74, 0.88), false)
	_version_label.name = "VersionLabel"
	meta_top.add_child(_version_label)
	_status_label = UITheme.make_label("", 10, Color(0.62, 0.66, 0.62, 0.9), false)
	_status_label.name = "UpdateStatusLabel"
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	meta_top.add_child(_status_label)
	_update_progress = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_BRASS_GLOW, 8.0)
	_update_progress.name = "UpdateProgressBar"
	_update_progress.show_percentage = true
	_update_progress.visible = false
	_update_progress.custom_minimum_size = Vector2(220.0, 8.0)
	meta_v.add_child(_update_progress)
	var updater_actions := HBoxContainer.new()
	updater_actions.name = "UpdaterActions"
	updater_actions.add_theme_constant_override("separation", 4)
	meta_v.add_child(updater_actions)
	_check_button = UITheme.make_ghost_button("Check Updates", Vector2(118.0, 26.0), Color(0.78, 0.80, 0.74, 0.88))
	_check_button.name = "CheckUpdatesButton"
	_check_button.add_theme_font_size_override("font_size", 10)
	_check_button.tooltip_text = "Check for updates"
	_check_button.pressed.connect(_on_check_updates_pressed)
	updater_actions.add_child(_check_button)
	_update_button = UITheme.make_ghost_button("Update & Restart", Vector2(126.0, 26.0), Color(0.78, 0.80, 0.74, 0.88))
	_update_button.name = "UpdateRestartButton"
	_update_button.add_theme_font_size_override("font_size", 10)
	_update_button.tooltip_text = "Download and restart"
	_update_button.disabled = true
	_update_button.pressed.connect(_on_update_pressed)
	updater_actions.add_child(_update_button)

	# Visual first: active mercenary 3D showroom between brand and menu.
	var showroom_col := VBoxContainer.new()
	showroom_col.name = "BootShowroom"
	showroom_col.custom_minimum_size = Vector2(250.0, 0.0)
	showroom_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showroom_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showroom_col.add_theme_constant_override("separation", 0)
	body.add_child(showroom_col)
	var boot_showroom = ShowroomScript.new()
	boot_showroom.name = "BootMercShowroom"
	boot_showroom.set_framing("full")
	boot_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boot_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	boot_showroom.custom_minimum_size = Vector2(230.0, 420.0)
	boot_showroom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showroom_col.add_child(boot_showroom)
	var boot_merc: MercenaryData = GameState.get_active_merc()
	if boot_merc == null:
		var roster_now := GameState.roster_dicts()
		if not roster_now.is_empty():
			boot_merc = MercenaryData.from_dict(roster_now[0] as Dictionary)
	if boot_merc != null:
		var boot_person := GameState.get_merc_dict(boot_merc.merc_uuid)
		if boot_person.is_empty():
			boot_person = boot_merc.to_dict()
		boot_showroom.set_merc_dict(boot_person, EraContext.default_side(era), era, "full", "weary" if bool(boot_person.get("wounded", false)) else "guard")

	# Right integrated field-office menu on a translucent ink scrim (no rounded dashboard card).
	var right_panel := PanelContainer.new()
	right_panel.name = "BootMenuPanel"
	right_panel.custom_minimum_size = Vector2(286.0, 0.0)
	right_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var scrim_style := StyleBoxFlat.new()
	scrim_style.bg_color = Color(0.022, 0.028, 0.024, 0.58)
	scrim_style.border_color = Color(0.74, 0.63, 0.40, 0.42)
	scrim_style.border_width_left = 2
	scrim_style.set_corner_radius_all(1)
	scrim_style.content_margin_left = 20.0
	scrim_style.content_margin_right = 14.0
	scrim_style.content_margin_top = 16.0
	scrim_style.content_margin_bottom = 14.0
	scrim_style.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	scrim_style.shadow_size = 12
	scrim_style.shadow_offset = Vector2(0.0, 4.0)
	right_panel.add_theme_stylebox_override("panel", scrim_style)
	body.add_child(right_panel)
	var right := VBoxContainer.new()
	right.name = "BootMenu"
	right.add_theme_constant_override("separation", 4)
	right_panel.add_child(right)
	var menu_kicker := UITheme.make_label("FIELD OFFICE", 10, UITheme.COLOR_BRASS_PALE, false)
	right.add_child(menu_kicker)
	var menu_title := UITheme.make_display_label("COMMAND POST", 25, UITheme.COLOR_BONE, false)
	right.add_child(menu_title)
	var menu_sub := UITheme.make_label("ORDERS  ·  MERCENARIES  ·  LAN", 10, Color(0.75, 0.77, 0.70, 0.78), false)
	right.add_child(menu_sub)
	var menu_rule := UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.35), 1)
	right.add_child(menu_rule)
	var menu_air := Control.new()
	menu_air.custom_minimum_size = Vector2(0.0, 4.0)
	right.add_child(menu_air)

	var has_roster := not GameState.roster.is_empty()
	var play := _make_menu_button("START HERE" if not has_roster else "PLAY", "deploy", true)
	play.name = "PlayButton"
	play.tooltip_text = "Command Post"
	play.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/hub.tscn"))
	right.add_child(play)
	var menu_air2 := Control.new()
	menu_air2.custom_minimum_size = Vector2(0.0, 3.0)
	right.add_child(menu_air2)
	var multi := _make_menu_button("LAN", "multiplayer", false)
	multi.name = "LobbyButton"
	multi.tooltip_text = "LAN co-op"
	multi.pressed.connect(func() -> void:
		GameState.request_shell_tab("lan")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	right.add_child(multi)
	var settings := _make_menu_button("SETTINGS", "settings", false)
	settings.name = "SettingsButton"
	settings.tooltip_text = "Preferences"
	settings.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/settings.tscn"))
	right.add_child(settings)
	var field_manual := _make_menu_button("FIELD MANUAL", "manual", false)
	field_manual.name = "FieldManualButton"
	field_manual.tooltip_text = "Controls and field guide"
	field_manual.pressed.connect(func() -> void: _open_onboarding(true))
	right.add_child(field_manual)
	var profile_btn := _make_menu_button("PROFILE", "profile", false)
	profile_btn.name = "ProfileButton"
	profile_btn.tooltip_text = "Saves and diagnostics"
	profile_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/profile.tscn"))
	right.add_child(profile_btn)
	right.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.22), 1))
	var quit := _make_menu_button("QUIT", "exit", false)
	quit.name = "QuitButton"
	quit.tooltip_text = "Close Janus"
	quit.pressed.connect(func(): get_tree().quit())
	right.add_child(quit)

	UITheme.play_entrance(root, 0.0, 0.18)
	_build_onboarding_overlay()


func _build_onboarding_overlay() -> void:
	if _onboarding_overlay != null:
		return
	_onboarding_overlay = OnboardingOverlayScript.new()
	_onboarding_overlay.name = "OnboardingOverlay"
	_onboarding_overlay.visible = false
	add_child(_onboarding_overlay)
	_onboarding_overlay.closed.connect(_on_onboarding_closed)


func _maybe_show_first_run_onboarding() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not GameState.should_show_onboarding():
		return
	_open_onboarding(false)


func _open_onboarding(manual: bool) -> void:
	if _onboarding_overlay == null:
		_build_onboarding_overlay()
	_onboarding_overlay.open(manual)


func _on_onboarding_closed(dont_show_again: bool, skipped: bool) -> void:
	if _onboarding_overlay == null:
		return
	if _onboarding_overlay.manual_mode:
		GameState.record_onboarding_replay()
	else:
		GameState.complete_onboarding(dont_show_again, skipped, _onboarding_overlay.current_step_index())
	UITheme.request_focus(find_child("PlayButton", true, false) as Control)


func _project_root() -> String:
	return ProjectSettings.globalize_path("res://")


func _local_version_file() -> String:
	var version_path := ProjectSettings.globalize_path("res://VERSION")
	if not FileAccess.file_exists(version_path):
		return "dev"
	var file := FileAccess.open(version_path, FileAccess.READ)
	if file == null:
		return "dev"
	var version := file.get_as_text().strip_edges()
	file.close()
	return version if version != "" else "dev"


func _local_version() -> String:
	var version := _local_version_file()
	var sha := _git_output(["rev-parse", "--short", "HEAD"])
	if sha.is_empty():
		return version
	return "%s (%s)" % [version, sha]


func _git_output(args: PackedStringArray) -> String:
	var output: Array = []
	var exit_code := OS.execute("git", args, output, true, false)
	if exit_code != 0 or output.is_empty():
		return ""
	return str(output[0]).strip_edges()


func _is_git_install() -> bool:
	return DirAccess.dir_exists_absolute(_project_root().path_join(".git"))


func _set_update_available(available: bool, button_text: String = "Update & Restart") -> void:
	_update_available = available
	if _update_button != null:
		_update_button.disabled = (not available) or _update_running
		_update_button.text = button_text


func _make_run_id(prefix: String) -> String:
	return "%s-%d-%d" % [prefix, int(Time.get_unix_time_from_system() * 1000.0), Time.get_ticks_usec()]


func _user_status_path(file_name: String) -> String:
	return ProjectSettings.globalize_path("user://%s" % file_name)


func _read_text_file(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


func _write_status_file(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func _launch_hidden(target: String, target_args: PackedStringArray) -> int:
	var vbs := _project_root().path_join(UpdaterLauncher.HIDDEN_LAUNCHER_FILE)
	if OS.get_name() == "Windows" and FileAccess.file_exists(vbs):
		var launcher_args := UpdaterLauncher.build_hidden_launch_args(vbs, target, target_args)
		var pid := OS.create_process("wscript.exe", launcher_args, false)
		if pid > 0:
			return pid
	return OS.create_process(target, target_args, false)


func _refresh_legacy_launcher_once() -> void:
	# Installs created before the windowless launcher have Play Janus.cmd pointing
	# directly at Godot, which leaves a console attached. Refresh the desktop
	# shortcut + wrapper once per version so the next launch has no extra window.
	if OS.get_name() != "Windows":
		return
	var root := _project_root()
	var wrapper_path := root.path_join("Play Janus.cmd")
	if not FileAccess.file_exists(wrapper_path):
		return
	if not UpdaterLauncher.launcher_needs_shortcut_refresh(_read_text_file(wrapper_path)):
		return
	var version := _local_version_file()
	var marker := _user_status_path("launcher-refresh.txt")
	if _read_text_file(marker).strip_edges() == version:
		return
	var ps1 := root.path_join("update.ps1")
	if not FileAccess.file_exists(ps1):
		return
	var args := UpdaterLauncher.build_powershell_refresh_args(ps1, root)
	if _launch_hidden("powershell.exe", args) <= 0:
		return
	var f := FileAccess.open(marker, FileAccess.WRITE)
	if f != null:
		f.store_string(version)
		f.close()


func _on_check_updates_pressed() -> void:
	if _checking or _update_running:
		return
	_status_label.text = "Checking..."
	_check_button.disabled = true
	_set_update_available(false)
	if OS.get_name() == "Windows":
		_start_windows_update_check()
		return
	_run_legacy_update_check()


func _start_windows_update_check() -> void:
	var root := _project_root()
	var update_ps1 := root.path_join("update.ps1")
	if not FileAccess.file_exists(update_ps1):
		_finish_check_error("updater script not found in %s." % root)
		return
	_check_status_file = _user_status_path("update-check.json")
	_check_run_id = _make_run_id("check")
	if not _write_status_file(_check_status_file, {
		"phase": "startup",
		"state": "running",
		"message": "Checking for updates...",
		"run_id": _check_run_id,
	}):
		_finish_check_error("could not write update status file.")
		return
	var ps_args := UpdaterLauncher.build_powershell_update_args(
		update_ps1, _check_status_file, root, _check_run_id, true
	)
	var pid := _launch_hidden("powershell.exe", ps_args)
	if pid <= 0:
		_finish_check_error("failed to launch update check.")
		return
	_checking = true
	_check_started_ms = Time.get_ticks_msec()
	_check_poll = 0.25


func _run_legacy_update_check() -> void:
	# Non-Windows fallback: VERSION comparison is unavailable, so use git SHAs.
	var local_v_file := _local_version_file()
	if _is_git_install():
		var fetch_out: Array = []
		var fetch_code := OS.execute("git", ["fetch", "--prune", "origin"], fetch_out, true, false)
		if fetch_code != 0:
			_finish_check_error("could not check online. Check your internet connection.")
			return
		var branch := _git_output(["rev-parse", "--abbrev-ref", "HEAD"])
		if branch.is_empty():
			branch = "main"
		var local_sha := _git_output(["rev-parse", "--short", "HEAD"])
		var remote_ref := "origin/%s" % branch
		var remote_sha := _git_output(["rev-parse", "--short", remote_ref])
		if remote_sha.is_empty():
			remote_ref = "origin/main"
			remote_sha = _git_output(["rev-parse", "--short", remote_ref])
		if local_sha.is_empty() or remote_sha.is_empty():
			_finish_check_error("could not determine local/remote version.")
			return
		var counts := ""
		if local_sha != remote_sha:
			counts = _git_output(["rev-list", "--left-right", "--count", "HEAD...%s" % remote_ref])
		var outcome := UpdaterLauncher.format_check_outcome(local_v_file, local_sha, {
			"mode": "git",
			"branch": branch,
			"local_sha": local_sha,
			"remote_sha": remote_sha,
			"counts": counts,
		})
		_apply_check_outcome(outcome)
		return
	_finish_check_error("could not check online (version check unavailable).")


func _apply_check_outcome(outcome: Dictionary) -> void:
	_checking = false
	_status_label.text = str(outcome.get("status", "Update status: could not check online."))
	_set_update_available(bool(outcome.get("available", false)), str(outcome.get("button_text", UpdaterLauncher.DEFAULT_UPDATE_BUTTON)))
	_check_button.disabled = false


func _finish_check_error(message: String) -> void:
	_checking = false
	_set_update_available(false)
	_check_button.disabled = false
	var clean := message.strip_edges()
	if clean.is_empty():
		clean = "could not check for updates."
	if clean.begins_with("Update status:"):
		_status_label.text = clean
	else:
		_status_label.text = "Update status: %s" % clean


func _poll_check_status() -> void:
	if not _checking:
		return
	var now := Time.get_ticks_msec()
	if now - _check_started_ms > CHECK_TIMEOUT_MS:
		_finish_check_error("check timed out.")
		return
	var parsed := UpdaterLauncher.parse_status_text(_read_text_file(_check_status_file), _check_run_id)
	if not bool(parsed["ok"]):
		return
	var state := str(parsed["state"])
	if state == "error":
		_finish_check_error(str(parsed["message"]))
		return
	if state == "done":
		_checking = false
		var data: Dictionary = parsed["data"]
		var outcome := UpdaterLauncher.format_check_outcome(
			_local_version_file(), _git_output(["rev-parse", "--short", "HEAD"]), data
		)
		_apply_check_outcome(outcome)


func _process(delta: float) -> void:
	if _update_running:
		_update_poll -= delta
		if _update_poll <= 0.0:
			_update_poll = UPDATE_POLL_INTERVAL
			_poll_update_status()
	if _checking:
		_check_poll -= delta
		if _check_poll <= 0.0:
			_check_poll = CHECK_POLL_INTERVAL
			_poll_check_status()


func _poll_update_status() -> void:
	if not _update_running:
		return
	var now := Time.get_ticks_msec()
	var text := _read_text_file(_update_status_file)
	if not text.is_empty() and text != _update_last_status_text:
		var parsed := UpdaterLauncher.parse_status_text(text, _update_run_id)
		if bool(parsed["ok"]):
			_update_last_status_text = text
			if str(parsed["phase"]) != "startup":
				_update_acknowledged = true
				_update_last_status_ms = now
			var state := str(parsed["state"])
			var message := str(parsed["message"])
			_status_label.text = "Update status: %s" % message
			var data: Dictionary = parsed["data"]
			if _update_progress != null:
				_update_progress.value = float(UpdaterLauncher.progress_percent(data, int(_update_progress.value)))
			if state == "error":
				_finish_update_error(message)
				return
			if state == "done":
				_finish_update_done()
				return
	if not _update_running:
		return
	now = Time.get_ticks_msec()
	if not _update_acknowledged:
		if now - _update_started_ms > UPDATE_START_TIMEOUT_MS:
			_finish_update_error("updater did not start.")
		return
	if now - _update_last_status_ms > UPDATE_STALL_TIMEOUT_MS:
		_finish_update_error("updater stopped responding.")


func _finish_update_error(message: String) -> void:
	_update_running = false
	_update_acknowledged = false
	if _update_progress != null:
		_update_progress.visible = false
	var clean := message.strip_edges()
	if clean.is_empty():
		clean = "update failed."
	_status_label.text = "Update failed: %s" % clean
	_set_update_available(_update_available)
	_check_button.disabled = false


func _finish_update_done() -> void:
	_update_running = false
	_update_acknowledged = false
	if _update_progress != null:
		_update_progress.value = 100.0
		_update_progress.visible = true
	_status_label.text = "Update complete. Restarting Janus..."
	await get_tree().create_timer(RELAUNCH_DELAY_SEC).timeout
	_relaunch_game()


func _relaunch_game() -> void:
	var root := _project_root()
	var launcher := root.path_join("Play Janus.cmd")
	var plan := UpdaterLauncher.build_relaunch_plan(
		root,
		OS.get_name() == "Windows",
		FileAccess.file_exists(launcher),
		OS.get_executable_path(),
		OS.get_cmdline_args()
	)
	var launched := false
	if OS.get_name() == "Windows":
		var vbs := root.path_join(UpdaterLauncher.HIDDEN_LAUNCHER_FILE)
		if FileAccess.file_exists(vbs):
			var target_args: PackedStringArray = plan.get("args", PackedStringArray())
			var launcher_args := UpdaterLauncher.build_hidden_launch_args(
				vbs, str(plan.get("target", "")), target_args
			)
			launched = OS.create_process("wscript.exe", launcher_args, false) > 0
		if not launched:
			var fallback_args: PackedStringArray = plan.get("fallback_args", PackedStringArray())
			launched = OS.create_process(str(plan.get("fallback_target", "")), fallback_args, false) > 0
	else:
		var exe := OS.get_executable_path()
		if not exe.is_empty():
			launched = OS.create_process(exe, OS.get_cmdline_args(), false) > 0
	if not launched:
		_status_label.text = "Update status: update complete. Close and restart Janus manually."
		_check_button.disabled = false
		_set_update_available(false)
		return
	get_tree().quit()


func _on_update_pressed() -> void:
	if _update_running or _checking:
		return
	if not _update_available:
		_status_label.text = "Update status: check for updates first."
		return
	if OS.get_name() != "Windows":
		_finish_update_error("the updater is only available on Windows.")
		return
	var root := _project_root()
	var update_ps1 := root.path_join("update.ps1")
	if not FileAccess.file_exists(update_ps1):
		_finish_update_error("no updater script found in %s." % root)
		return
	_update_status_file = _user_status_path("update-status.json")
	_update_run_id = _make_run_id("update")
	_update_last_status_text = ""
	_update_acknowledged = false
	if not _write_status_file(_update_status_file, {
		"phase": "startup",
		"state": "running",
		"message": "Starting updater...",
		"progress": 0,
		"run_id": _update_run_id,
	}):
		_finish_update_error("could not write update status file.")
		return
	_status_label.text = "Update status: starting update..."
	if _update_progress != null:
		_update_progress.value = 0.0
		_update_progress.visible = true
	_update_button.disabled = true
	_check_button.disabled = true
	_update_running = true
	_update_poll = 0.25
	_update_started_ms = Time.get_ticks_msec()
	_update_last_status_ms = _update_started_ms
	var ps_args := UpdaterLauncher.build_powershell_update_args(
		update_ps1, _update_status_file, root, _update_run_id, false
	)
	var pid := _launch_hidden("powershell.exe", ps_args)
	if pid <= 0:
		_finish_update_error("failed to launch updater.")
		return
	_status_label.text = "Update status: updating... the game will restart automatically when finished."
