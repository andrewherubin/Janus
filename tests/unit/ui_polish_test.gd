extends "res://tests/framework/test_case.gd"

## Headless checks for the command-post UX/visual polish pass: layered
## backdrop/emblem helpers, panel/button states, screen hierarchy and clarity,
## copyable lobby host info, compact layouts and headless-safe motion helpers.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_polish_ui_save.json"
const UI_JOURNAL_PATH := "user://test_polish_ui_journal.json"
const SAFE_WIDTH := 1224.0
const SAFE_HEIGHT := 684.0

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_cleanup_ui_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid
	GameState.last_result = ""
	GameState.active_contract = null


func after_each() -> void:
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
	_cleanup_ui_files()


func _cleanup_ui_files() -> void:
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(path + ".tmp"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_polish_ui_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _bg(button: Button, style_name: String = "normal") -> Color:
	var box := button.get_theme_stylebox(style_name) as StyleBoxFlat
	return box.bg_color if box != null else Color(0, 0, 0, 0)


func _chip_text(chip: PanelContainer) -> String:
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func _panel_style(panel: PanelContainer) -> StyleBoxFlat:
	return panel.get_theme_stylebox("panel") as StyleBoxFlat


func _assert_fits(root: Control, label: String) -> void:
	var min_size := root.get_combined_minimum_size()
	assert_greater(min_size.x, 0.0, "%s min width should be measurable" % label)
	assert_greater(min_size.y, 0.0, "%s min height should be measurable" % label)
	assert_less_equal(min_size.x, SAFE_WIDTH, "%s min width %.1f exceeds safe content width %.1f" % [label, min_size.x, SAFE_WIDTH])
	assert_less_equal(min_size.y, SAFE_HEIGHT, "%s min height %.1f exceeds safe content height %.1f" % [label, min_size.y, SAFE_HEIGHT])


func _visible_text_stats(root: Node, acc: Dictionary) -> void:
	if root is CanvasItem and not (root as CanvasItem).visible:
		return
	var text_value := ""
	if root is Label:
		text_value = (root as Label).text
	elif root is Button:
		text_value = (root as Button).text
	var clean := text_value.strip_edges()
	if clean != "":
		acc["chars"] = int(acc.get("chars", 0)) + clean.length()
		acc["words"] = int(acc.get("words", 0)) + clean.split(" ", false).size()
		for line in clean.split("\n"):
			acc["max_line"] = maxi(int(acc.get("max_line", 0)), line.length())
	for child in root.get_children():
		_visible_text_stats(child, acc)


func _assert_text_budget(label: String, root: Node, char_budget: int, word_budget: int, max_line_budget: int = 130) -> void:
	var acc := {"chars": 0, "words": 0, "max_line": 0}
	_visible_text_stats(root, acc)
	assert_less_equal(int(acc["chars"]), char_budget, "%s visible text too dense (%d chars > %d)" % [label, int(acc["chars"]), char_budget])
	assert_less_equal(int(acc["words"]), word_budget, "%s visible words too dense (%d words > %d)" % [label, int(acc["words"]), word_budget])
	assert_less_equal(int(acc["max_line"]), max_line_budget, "%s has a long visible line (%d chars > %d)" % [label, int(acc["max_line"]), max_line_budget])


func test_atmospheric_shell_and_utility_text_density_budgets() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	_assert_text_budget("boot", boot, 220, 35, 60)
	boot.free()

	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	var budgets := {
		"deploy": [430, 85],
		"mercenaries": [700, 130],
		"recruit": [700, 130],
		"contracts": [620, 115],
		"armory": [760, 145],
		"multiplayer": [340, 60],
	}
	for tab_id in ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]:
		shell.call("_switch_tab", tab_id, false)
		var budget: Array = budgets[tab_id]
		_assert_text_budget("hub_%s" % tab_id, shell, int(budget[0]), int(budget[1]))
	shell.call("_switch_tab", "deploy", false)
	(shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	(shell.find_child("ContractLockButton", true, false) as Button).pressed.emit()
	_assert_text_budget("hub_armory_ready", shell, 780, 150)
	shell.free()

	GameState.active_contract = ContractData.new("wwii_patrol", "wwii", false, 1.0, "wwii_patrol")
	var loading: Control = (load("res://game/src/ui/loading.tscn") as PackedScene).instantiate() as Control
	loading.set("handoff_enabled", false)
	loading.call("_build_ui")
	_assert_text_budget("loading", loading, 220, 30, 80)
	loading.free()

	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	_assert_text_budget("settings", settings, 560, 110, 60)
	settings.free()

	var profile: Control = (load("res://game/src/ui/profile.tscn") as PackedScene).instantiate() as Control
	profile.call("_ready")
	_assert_text_budget("profile", profile, 760, 100, 130)
	profile.free()

	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	_assert_text_budget("lobby", lobby, 200, 40, 60)
	lobby.free()

	GameState.last_result = "completed"
	GameState.last_result_cause = ""
	GameState.objectives.clear()
	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(GameState.roster, "completed", 1.0, false, 0)
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	_assert_text_budget("results", results, 760, 140, 100)
	results.free()

	var overlay := OnboardingOverlay.new()
	overlay.open(true)
	_assert_text_budget("onboarding", overlay, 240, 35, 120)
	overlay.free()


func test_visual_glyph_swatch_and_meter_helpers() -> void:
	var glyph := UITheme.make_glyph("deploy", 22.0, UITheme.COLOR_GOLD, 0.9)
	assert_true(glyph is CommandGlyph)
	assert_eq(glyph.custom_minimum_size, Vector2(22.0, 22.0))
	assert_eq(glyph.glyph, "deploy")
	glyph.set_glyph("skull", UITheme.COLOR_DANGER, 0.7)
	assert_eq(glyph.glyph, "skull")
	assert_in_delta(glyph.line_alpha, 0.7, 0.001)
	glyph.free()
	for glyph_name in [
		"rotate", "map", "medic", "ammo", "kit_medic", "kit_radio", "brodie",
		"brodie_netted", "stahlhelm", "stahlhelm_netted", "trench", "crater",
		"pillbox", "ruin", "aid_post", "barbed_wire", "dugout",
	]:
		var g := UITheme.make_glyph(glyph_name, 18.0)
		assert_eq(g.glyph, glyph_name)
		g.free()

	var swatch := Button.new()
	UITheme.style_swatch_button(swatch, UITheme.COLOR_INFO, true)
	assert_true(bool(swatch.get_meta("swatch_selected")))
	assert_eq(swatch.get_meta("swatch_color"), UITheme.COLOR_INFO)
	var swatch_box := swatch.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(swatch_box.border_width_bottom, 3)
	assert_true(bool(swatch.get_meta("ui_sound_wired", false)))
	swatch.free()

	var meter := UITheme.make_meter_row("DMG", "35-45", 0.7, UITheme.COLOR_GOLD, 40.0)
	assert_eq(meter.get_node("MeterValue").text, "35-45")
	var bar := meter.find_child("MeterBar", true, false) as ProgressBar
	assert_in_delta(bar.value, 70.0, 0.001)
	meter.free()

	var pips := UITheme.make_gear_pips(2, 4, UITheme.COLOR_GOLD, 6.0)
	assert_eq(pips.get_child_count(), 4)
	assert_eq(pips.get_node("Pip_0").custom_minimum_size, Vector2(6.0, 6.0))
	pips.free()
	assert_eq(UITheme.helmet_variant_glyph("netted"), "helmet_netted")
	assert_eq(UITheme.helmet_variant_glyph("brodie"), "brodie")
	assert_eq(UITheme.helmet_variant_glyph("brodie_netted"), "brodie_netted")
	assert_eq(UITheme.helmet_variant_glyph("stahlhelm"), "stahlhelm")
	assert_eq(UITheme.helmet_variant_glyph("stahlhelm_netted"), "stahlhelm_netted")
	assert_eq(UITheme.gear_variant_glyph("medic_satchel"), "kit_medic")
	assert_eq(UITheme.gear_variant_glyph("wire_cutters"), "kit_tools")
	assert_eq(UITheme.gear_variant_glyph("field_telephone"), "kit_radio")


func test_backdrop_layers_emblem_and_headless_safe_motion_helpers() -> void:
	var root := Control.new()
	UITheme.add_backdrop(root)
	for node_name in ["Backdrop", "BackdropGradient", "BackdropArt", "BackdropAccent", "BackdropTopRule"]:
		var layer := root.get_node_or_null(node_name) as Control
		assert_is_not_null(layer, "missing backdrop layer %s" % node_name)
		assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var art := root.get_node_or_null("BackdropArt") as CommandBackdrop
	assert_is_not_null(art)
	assert_true(art is CommandBackdrop)
	assert_eq(root.get_child(0).name, "Backdrop")
	assert_eq(root.get_child(2).name, "BackdropArt")

	var emblem := UITheme.make_emblem(52.0, UITheme.COLOR_WARNING, 0.75)
	assert_true(emblem is CommandEmblem)
	assert_eq(emblem.custom_minimum_size, Vector2(52.0, 52.0))
	assert_eq(emblem.emblem_color, UITheme.COLOR_WARNING)
	assert_in_delta(emblem.line_alpha, 0.75, 0.001)
	assert_eq(emblem.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	emblem.set_emblem_color(UITheme.COLOR_SUCCESS, 0.5)
	assert_eq(emblem.emblem_color, UITheme.COLOR_SUCCESS)
	assert_in_delta(emblem.line_alpha, 0.5, 0.001)
	emblem.free()

	var plain := Control.new()
	plain.modulate.a = 0.55
	UITheme.play_entrance(plain, 0.0, 0.1)
	assert_in_delta(plain.modulate.a, 0.55, 0.001, "headless/no-tree entrance must be a no-op")
	plain.modulate.a = 1.0
	UITheme.play_entrance(null)
	plain.free()

	var btn := Button.new()
	UITheme.set_button_enabled(btn, false, "Unavailable")
	assert_true(btn.disabled)
	assert_eq(btn.tooltip_text, "Unavailable")
	UITheme.set_button_enabled(btn, true)
	assert_false(btn.disabled)
	UITheme.set_button_enabled(null, true)
	btn.free()
	root.free()


func test_theme_depth_variants_and_polish_helpers() -> void:
	for kind in ["panel", "alt", "inset", "hero", "status", "card", "banner", "brass", "rail", "modal"]:
		var panel := UITheme.make_panel(str(kind), 10)
		var style := _panel_style(panel)
		assert_is_not_null(style, "panel kind %s missing style" % kind)
		if kind in ["panel", "hero", "status", "card", "banner", "brass", "modal"]:
			assert_greater(style.shadow_size, 0, "expected depth shadow on %s" % kind)
		panel.free()
	var hero := UITheme.make_panel("hero", 12)
	var hero_style := _panel_style(hero)
	assert_greater_equal(hero_style.border_width_top, 3)
	UITheme.restyle_panel(hero, "rail", 9, UITheme.COLOR_INFO)
	var rail_style := _panel_style(hero)
	assert_eq(rail_style.border_width_left, 4)
	assert_eq(rail_style.border_color, UITheme.COLOR_INFO)
	UITheme.restyle_panel(null, "rail")
	hero.free()

	var primary := UITheme.make_button("Deploy", "primary", Vector2(160.0, 46.0))
	var primary_focus := primary.get_theme_stylebox("focus") as StyleBoxFlat
	assert_is_not_null(primary_focus)
	assert_greater(primary_focus.expand_margin_left, 0.0, "focus ring should sit outside the button")
	assert_greater((primary.get_theme_stylebox("normal") as StyleBoxFlat).shadow_size, 0)
	assert_eq(_bg(primary, "normal"), UITheme.COLOR_GOLD)
	primary.free()

	var ghost := UITheme.make_button("Ghost", "ghost")
	assert_eq(_bg(ghost, "normal").a, 0.0)
	ghost.free()

	var section := UITheme.make_section_header("Contracts", "Reveal to inspect", UITheme.COLOR_WARNING)
	assert_is_not_null(section.get_node_or_null("SectionRail"))
	var hint := section.find_child("SectionHint", true, false) as Label
	assert_is_not_null(hint)
	assert_eq(hint.text, "REVEAL TO INSPECT")
	var section_style := (section.get_node("SectionRail") as ColorRect)
	assert_eq(section_style.color, UITheme.COLOR_WARNING)
	section.free()

	var tile := UITheme.make_stat_tile("Origin", "Ancre", UITheme.COLOR_BRASS_PALE, 13, 80.0)
	assert_is_not_null(tile.get_meta("value_label"))
	assert_eq((tile.get_meta("value_label") as Label).text, "Ancre")
	UITheme.set_stat_tile(tile, "Somme", UITheme.COLOR_SUCCESS)
	assert_eq((tile.get_meta("value_label") as Label).text, "Somme")
	assert_eq(_panel_style(tile).border_color, Color(UITheme.COLOR_SUCCESS.r, UITheme.COLOR_SUCCESS.g, UITheme.COLOR_SUCCESS.b, 0.72))
	UITheme.set_stat_tile(null, "ignored")
	tile.free()

	var keycap := UITheme.make_keycap("E", UITheme.COLOR_GOLD)
	assert_eq((keycap.find_child("KeycapLabel", true, false) as Label).text, "E")
	var keycap_style := _panel_style(keycap)
	assert_greater_equal(keycap_style.border_width_bottom, 3)
	keycap.free()

	var dot := UITheme.make_status_dot(UITheme.COLOR_SUCCESS, 8.0)
	assert_eq(dot.custom_minimum_size, Vector2(8.0, 8.0))
	dot.free()

	var bar := UITheme.make_progress_bar(25.0, 100.0, UITheme.COLOR_GOLD, 7.0)
	UITheme.restyle_progress_bar(bar, UITheme.COLOR_DANGER)
	var fill := bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_eq(fill.bg_color, UITheme.COLOR_DANGER)
	UITheme.restyle_progress_bar(null, UITheme.COLOR_DANGER)
	bar.free()

	var theme := UITheme.build_theme()
	assert_true(theme.get_stylebox("panel", "TooltipPanel") is StyleBoxFlat)
	assert_is_not_null(theme.get_stylebox("focus", "Button"))


func test_boot_identity_hierarchy_updater_group_and_primary_action() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	assert_is_not_null(boot.find_child("BackdropArt", true, false))
	assert_is_not_null(boot.find_child("BootLogoFrame", true, false))
	var tags := boot.find_child("BootTags", true, false) as HBoxContainer
	assert_is_not_null(tags)
	assert_greater_equal(tags.get_child_count(), 4)
	for tag in tags.get_children():
		assert_true((tag as Control).find_child("Glyph", true, false) is CommandGlyph, "boot tags should be visual glyph badges")
	var play := boot.find_child("PlayButton", true, false) as Button
	assert_is_not_null(play)
	assert_eq(_bg(play), UITheme.COLOR_GOLD)
	assert_greater_equal(play.custom_minimum_size.y, 46.0)
	assert_is_not_null(play.tooltip_text)
	var updater_panel := boot.find_child("UpdaterPanel", true, false) as PanelContainer
	assert_is_not_null(updater_panel)
	var check := boot.find_child("CheckUpdatesButton", true, false) as Button
	var update := boot.find_child("UpdateRestartButton", true, false) as Button
	assert_true(updater_panel.is_ancestor_of(check))
	assert_true(updater_panel.is_ancestor_of(update))
	assert_true(update.disabled)
	assert_is_not_null(boot.find_child("UpdaterActions", true, false))
	var progress := boot.find_child("UpdateProgressBar", true, false) as ProgressBar
	assert_is_not_null(progress)
	assert_false(progress.visible)
	assert_is_not_null(boot.find_child("BootOperativeStage", true, false))
	_assert_fits(boot.find_child("BootLayout", true, false) as Control, "BootLayout")
	boot.free()

	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var empty_boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	empty_boot.call("_build_ui")
	assert_true((empty_boot.find_child("PlayButton", true, false) as Button).text.contains("START HERE"))
	assert_true((empty_boot.find_child("BootEmptyGlyph", true, false) as CommandGlyph).visible)
	assert_true((empty_boot.find_child("BootOperativeSummary", true, false) as Label).text.contains("NO OPERATIVE"))
	assert_is_null(empty_boot.find_child("StartHint", true, false))
	empty_boot.free()


func test_shell_command_chrome_tabs_flow_and_empty_deploy_state() -> void:
	GameState.player_xp = 120
	GameState.player_level = 2
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	assert_is_not_null(hub.find_child("FlowStrip", true, false))
	assert_is_not_null(hub.find_child("TabBar", true, false))
	var xp_bar := hub.find_child("PlayerXpBar", true, false) as ProgressBar
	assert_is_not_null(xp_bar)
	assert_eq(xp_bar.max_value, 150.0)
	assert_eq(xp_bar.value, 20.0)
	var active_tab := hub.find_child("Tab_deploy", true, false) as Button
	var inactive_tab := hub.find_child("Tab_contracts", true, false) as Button
	assert_ne(_bg(active_tab), _bg(inactive_tab))
	var active_box := active_tab.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(active_box.border_width_bottom, 3, "active tab should carry a brass underline rail")
	assert_eq(active_box.border_color, UITheme.COLOR_GOLD)
	assert_is_not_null(active_tab.find_child("ButtonGlyph", true, false))
	for flow_id in ["FlowStep_Deploy", "FlowStep_Contracts", "FlowStep_Armory"]:
		var flow_node := hub.find_child(flow_id, true, false) as PanelContainer
		assert_is_not_null(flow_node)
		assert_is_not_null(flow_node.find_child("FlowGlyph", true, false))
	var empty_panel := hub.find_child("EmptyRosterPanel", true, false) as PanelContainer
	assert_is_not_null(empty_panel)
	assert_false(empty_panel.visible)

	var roster_box := hub.find_child("DeployRosterList", true, false) as VBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	var card0 := roster_box.get_child(0) as Button
	var card1 := roster_box.get_child(1) as Button
	assert_greater_equal(card0.custom_minimum_size.y, 34.0)
	assert_is_not_null(card0.find_child("CardActiveChip", true, false))
	assert_is_null(card1.find_child("CardActiveChip", true, false))
	assert_is_not_null(card0.find_child("Glyph", true, false))
	var selected_style := card0.get_theme_stylebox("normal") as StyleBoxFlat
	var idle_style := card1.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(selected_style.border_width_left, 5)
	assert_eq(idle_style.border_width_left, 3)
	var active_bay := hub.find_child("DeployActiveBay", true, false) as PlatformBay
	assert_is_not_null(active_bay)
	assert_true(active_bay.is_selected())
	var active_bay_style := active_bay.get_theme_stylebox("normal") as StyleBoxFlat
	assert_greater_equal(active_bay_style.border_width_left, 5)

	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	hub.call("_refresh_deploy")
	hub.call("_refresh_chrome")
	assert_true(empty_panel.visible)
	assert_true((hub.find_child("EmptyRosterLabel", true, false) as Label).visible)
	assert_true((hub.find_child("DeployLockButton", true, false) as Button).disabled)
	assert_eq(_chip_text(hub.find_child("CapacityChip", true, false) as PanelContainer), "ROSTER 0/3")
	_assert_fits(hub.find_child("CommandShellRoot", true, false) as Control, "CommandShellRoot")
	hub.free()


func test_shell_armory_readiness_checklist_and_empty_gating() -> void:
	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	shell.call("_switch_tab", "deploy", false)
	(shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	(shell.find_child("ContractLockButton", true, false) as Button).pressed.emit()
	assert_eq(shell.get("_active_tab"), "armory")
	assert_is_not_null(shell.find_child("ArmoryContractPanel", true, false))
	var deploy := shell.find_child("DeployButton", true, false) as Button
	assert_false(deploy.disabled)
	assert_eq(_bg(deploy), UITheme.COLOR_GOLD)
	assert_greater_equal(deploy.custom_minimum_size.y, 40.0)
	var check_panel := shell.find_child("DeployCheckPanel", true, false) as PanelContainer
	assert_is_not_null(check_panel)
	assert_eq(_panel_style(check_panel).border_color, UITheme.COLOR_SUCCESS)
	assert_eq(_chip_text(shell.find_child("ReadinessChip", true, false) as PanelContainer), "READY")
	var row0 := (shell.find_child("RosterBox", true, false) as HBoxContainer).get_child(0) as Button
	var row0_style := row0.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(row0_style.border_width_left, 5)
	var target_palette := "khaki" if GameState.roster[0].uniform_palette != "khaki" else "field_brown"
	var option := shell.find_child("ArmoryUniformOption_%s" % target_palette, true, false) as Button
	assert_is_not_null(option)
	assert_eq(option.get_meta("swatch_color"), IdentityRules.uniform_color(target_palette))
	option.pressed.emit()
	assert_eq(GameState.roster[0].uniform_palette, target_palette)
	assert_true(bool(option.get_meta("swatch_selected", false)))
	assert_true((option.find_child("SwatchCheck", true, false) as Control).visible)
	assert_eq(_chip_text(shell.find_child("ReadinessChip", true, false) as PanelContainer), "READY")
	# Changing tab away disables preview rendering on the armory bay.
	var armory_bay := shell.find_child("ArmoryBay", true, false) as PlatformBay
	var armory_model := armory_bay.get_model()
	shell.call("_switch_tab", "deploy", false)
	assert_eq(armory_model.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_DISABLED)
	shell.call("_switch_tab", "armory", false)
	shell.free()

	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	GameState.active_contract = null
	var empty: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	empty.call("_ready")
	empty.call("_switch_tab", "armory", false)
	var empty_deploy := empty.find_child("DeployButton", true, false) as Button
	assert_true(empty_deploy.disabled)
	assert_is_not_null(empty.find_child("EmptyRosterHint", true, false))
	assert_true((empty.find_child("EquipButton", true, false) as Button).disabled)
	assert_true((empty.find_child("UnequipButton", true, false) as Button).disabled)
	assert_eq(_chip_text(empty.find_child("ReadinessChip", true, false) as PanelContainer), "NO OPERATIVE")
	var empty_check := empty.find_child("DeployCheckPanel", true, false) as PanelContainer
	assert_eq(_panel_style(empty_check).border_color, UITheme.COLOR_DANGER)
	_assert_fits(empty.find_child("Page_armory", true, false) as Control, "ArmoryPage")
	empty.free()


func test_lobby_status_chips_squad_slots_and_copyable_host_address() -> void:
	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	assert_eq(_chip_text(lobby.find_child("ConnectionChip", true, false) as PanelContainer), "OFFLINE")
	assert_eq(_chip_text(lobby.find_child("SquadChip", true, false) as PanelContainer), "0/7")
	assert_true(_chip_text(lobby.find_child("VersionChip", true, false) as PanelContainer).begins_with("v"))
	var host_btn := lobby.find_child("HostButton", true, false) as Button
	assert_eq(_bg(host_btn), UITheme.COLOR_GOLD)
	var start_btn := lobby.find_child("StartButton", true, false) as Button
	assert_true(start_btn.disabled)
	assert_true((lobby.find_child("DisconnectButton", true, false) as Button).disabled)
	assert_false((lobby.find_child("ConnectedActions", true, false) as Control).visible)
	assert_true((lobby.find_child("LobbyIdleHero", true, false) as Control).visible)
	assert_false((lobby.find_child("LobbyConnectedPanel", true, false) as Control).visible)
	var info := lobby.find_child("HostAddressInfo", true, false) as LineEdit
	assert_is_not_null(info)
	assert_false(info.editable)
	assert_true(info.text.ends_with(":7000"))
	assert_true((lobby.call("_host_share_text") as String).ends_with(":7000"))
	var slots := lobby.find_child("SquadSlots", true, false) as VBoxContainer
	assert_is_not_null(slots.get_node_or_null("EmptySlotsLabel"))
	var copy_btn := lobby.find_child("CopyHostAddressButton", true, false) as Button
	assert_is_not_null(copy_btn)
	lobby.call("_on_copy_host_address")
	var status := lobby.find_child("LobbyStatus", true, false) as Label
	assert_true(status.text.contains("Copied"))
	assert_eq(copy_btn.text, "COPIED")
	var status_row := lobby.find_child("LobbyStatusPanel", true, false) as PanelContainer
	assert_is_not_null(status_row)
	_assert_fits(lobby.find_child("LobbyRoot", true, false) as Control, "LobbyRoot")
	lobby.free()


func test_results_outcome_banner_meta_chips_and_primary_action_swap() -> void:
	GameState.last_result = "completed"
	GameState.active_contract = ContractData.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german_empire")
	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "completed", 1.0, false, GameState.player_xp
	)
	GameState.player_xp = int(GameState.last_reward_summary.get("player_xp_after", 0))
	GameState.player_level = int(GameState.last_reward_summary.get("player_level_after", 1))
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_is_not_null(results.find_child("OutcomeBanner", true, false))
	var emblem := results.find_child("OutcomeEmblem", true, false) as CommandEmblem
	assert_is_not_null(emblem)
	assert_eq(emblem.emblem_color, UITheme.COLOR_SUCCESS)
	assert_eq(_chip_text(results.find_child("ContractMetaChip", true, false) as PanelContainer), "WW1_OVER_THE_TOP")
	assert_false(_chip_text(results.find_child("MissionMetaChip", true, false) as PanelContainer).is_empty())
	assert_true(_chip_text(results.find_child("EraMetaChip", true, false) as PanelContainer).contains("WW1"))
	assert_true(_chip_text(results.find_child("RiskMetaChip", true, false) as PanelContainer).contains("STANDARD"))
	var result_side := results.find_child("ResultSideChip", true, false) as PanelContainer
	assert_is_not_null(result_side)
	assert_eq(_chip_text(result_side), "GERMAN")
	assert_is_not_null(results.find_child("RewardsPanel", true, false))
	assert_is_not_null(results.find_child("ProgressionPanel", true, false))
	assert_is_not_null(results.find_child("UnlockPanel", true, false))
	var xp_bar := results.find_child("PlayerXpBar", true, false) as ProgressBar
	assert_is_not_null(xp_bar)
	assert_greater(xp_bar.max_value, 0.0)
	var deploy_again := results.find_child("DeployAgainButton", true, false) as Button
	var hub_btn := results.find_child("ReturnToHubButton", true, false) as Button
	assert_false(deploy_again.disabled)
	assert_eq(_bg(deploy_again), UITheme.COLOR_GOLD)
	assert_ne(_bg(hub_btn), UITheme.COLOR_GOLD)
	_assert_fits(results.find_child("ResultsRoot", true, false) as Control, "ResultsRoot")
	results.free()

	GameState.last_result = "all_dead"
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq((failed.find_child("OutcomeEmblem", true, false) as CommandEmblem).emblem_color, UITheme.COLOR_DANGER)
	var failed_deploy := failed.find_child("DeployAgainButton", true, false) as Button
	var failed_hub := failed.find_child("ReturnToHubButton", true, false) as Button
	assert_true(failed_deploy.disabled)
	assert_eq(_bg(failed_hub), UITheme.COLOR_GOLD)
	assert_ne(_bg(failed_deploy), UITheme.COLOR_GOLD)
	failed.free()


func test_settings_grouped_panels_keycaps_and_actions() -> void:
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	for node_name in ["ControlsPanel", "PreferencesPanel", "AimSettingsPanel", "DisplaySettingsPanel", "SettingsStatusPanel", "SettingsActions"]:
		assert_is_not_null(settings.find_child(node_name, true, false), "missing settings group %s" % node_name)
	var controls := settings.find_child("ControlsList", true, false) as VBoxContainer
	assert_eq(controls.get_child_count(), 6)
	for row in controls.get_children():
		assert_is_not_null((row as Node).find_child("Keycap", true, false))
	var slider := settings.find_child("SensitivitySlider", true, false) as HSlider
	assert_greater_equal(slider.custom_minimum_size.y, 28.0)
	assert_eq(slider.focus_mode, Control.FOCUS_ALL)
	var save := settings.find_child("SaveSettingsButton", true, false) as Button
	assert_eq(_bg(save), UITheme.COLOR_GOLD)
	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_true(status.text.contains("saved locally"))
	_assert_fits(settings.find_child("SettingsRoot", true, false) as Control, "SettingsRoot")
	settings.free()


func test_request_focus_headless_safe_and_full_roster_fits_720p() -> void:
	var button := Button.new()
	UITheme.request_focus(button)
	UITheme.request_focus(null)
	button.free()

	GameState.roster.clear()
	for i in range(3):
		var merc := RosterRules.recruit_merc(700 + i, i + 1, ["vanguard", "marksman", "specialist"][i])
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = GameState.roster[0].merc_uuid
	GameState.player_xp = 260
	GameState.player_level = 3
	GameState.active_contract = ContractData.new("ww1_stand_to", "ww1", true, 1.2, "ww1_stand_to", "british_commonwealth")
	GameState.last_result = "completed"
	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "completed", 1.2, true, GameState.player_xp
	)

	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	_assert_fits(hub.find_child("CommandShellRoot", true, false) as Control, "CommandShellRoot full roster")
	var chrome_height := (hub.find_child("ScreenHeader", true, false) as Control).get_combined_minimum_size().y
	chrome_height += (hub.find_child("HeaderRule", true, false) as Control).get_combined_minimum_size().y
	chrome_height += (hub.find_child("TabBar", true, false) as Control).get_combined_minimum_size().y
	chrome_height += (hub.find_child("FlowStrip", true, false) as Control).get_combined_minimum_size().y
	chrome_height += 24.0
	for tab_id in ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]:
		hub.call("_switch_tab", tab_id, false)
		var page := hub.find_child("Page_%s" % tab_id, true, false) as Control
		var page_min := page.get_combined_minimum_size()
		_assert_fits(page, "Page_%s full roster" % tab_id)
		assert_less_equal(
			chrome_height + page_min.y,
			SAFE_HEIGHT,
			"Page_%s with command chrome needs %.1f px (safe %.1f)" % [tab_id, chrome_height + page_min.y, SAFE_HEIGHT]
		)
	hub.free()

	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	_assert_fits(lobby.find_child("LobbyRoot", true, false) as Control, "LobbyRoot active contract")
	lobby.free()

	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	_assert_fits(results.find_child("ResultsRoot", true, false) as Control, "ResultsRoot full roster")
	results.free()
