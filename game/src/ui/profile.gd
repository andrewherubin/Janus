extends Control

## Local-only profile, save/backup management, journal and diagnostics screen.

var _summary_label: Label
var _save_status_label: Label
var _status_panel: PanelContainer
var _diagnostics_text: TextEdit
var _journal_text: Label
var _export_status_label: Label
var _confirm_panel: PanelContainer
var _confirm_message: Label
var _confirm_button: Button
var _restore_button: Button
var _delete_button: Button
var _pending_action := ""
var _action_status_text := ""
var _action_status_ok := true


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_refresh()
	UITheme.request_focus(find_child("BackToHubButton", true, false) as Control)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "ProfileRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"Janus Company // Personnel & Records",
		"Profile & Diagnostics",
		StoryCopy.PROFILE_SUBTITLE
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back to Hub", "secondary", Vector2(122.0, 38.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.tooltip_text = "Return to the Hub roster."
	hub_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	header_right.add_child(hub_btn)
	var menu_btn := UITheme.make_button("Main Menu", "ghost", Vector2(98.0, 38.0))
	menu_btn.name = "MainMenuButton"
	menu_btn.tooltip_text = "Return to the main menu."
	menu_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_btn)

	var body := HBoxContainer.new()
	body.name = "ProfileBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	var left := UITheme.make_panel("panel", 14)
	left.name = "LocalProfilePanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 7)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Local Profile", "Single profile per PC", UITheme.COLOR_GOLD))
	_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_summary_label.name = "ProfileSummaryLabel"
	_summary_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lv.add_child(_summary_label)

	_status_panel = UITheme.make_panel("alt", 9)
	_status_panel.name = "SaveStatusPanel"
	lv.add_child(_status_panel)
	_save_status_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_SUCCESS, true)
	_save_status_label.name = "SaveStatusLabel"
	_status_panel.add_child(_save_status_label)

	var save_row := HBoxContainer.new()
	save_row.name = "ProfileActionRow"
	save_row.add_theme_constant_override("separation", 8)
	lv.add_child(save_row)
	var save_btn := UITheme.make_button("Save Now", "secondary", Vector2(112.0, 38.0))
	save_btn.name = "SaveNowButton"
	save_btn.tooltip_text = "Write the current profile to the local save file."
	save_btn.pressed.connect(_on_save_now_pressed)
	save_row.add_child(save_btn)
	_restore_button = UITheme.make_button("Restore Latest Backup", "secondary", Vector2(176.0, 38.0))
	_restore_button.name = "RestoreBackupButton"
	_restore_button.tooltip_text = "Replace the current profile with the newest valid local backup."
	_restore_button.pressed.connect(func() -> void: _request_action("restore_backup"))
	save_row.add_child(_restore_button)

	var new_btn := UITheme.make_button("New Profile (Archive & Reset)", "secondary", Vector2(0.0, 38.0))
	new_btn.name = "NewProfileButton"
	new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_btn.tooltip_text = "Archive the current save as a local backup, then start a fresh roster and progression. Local settings are kept."
	new_btn.pressed.connect(func() -> void: _request_action("new_profile"))
	lv.add_child(new_btn)

	var delete_btn := UITheme.make_button("Delete Save & Start Fresh", "danger", Vector2(0.0, 38.0))
	delete_btn.name = "DeleteProfileButton"
	delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_btn.tooltip_text = "Remove the local save, journal and backups from this PC, then start a fresh profile."
	delete_btn.pressed.connect(func() -> void: _request_action("delete_profile"))
	lv.add_child(delete_btn)
	_delete_button = delete_btn

	var reset_tutorial_btn := UITheme.make_button("Re-arm First-Run Tutorial", "ghost", Vector2(0.0, 36.0))
	reset_tutorial_btn.name = "ResetTutorialButton"
	reset_tutorial_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_tutorial_btn.tooltip_text = "Show the first-run field manual automatically again on the next launch."
	reset_tutorial_btn.pressed.connect(func() -> void: _request_action("reset_tutorial"))
	lv.add_child(reset_tutorial_btn)

	_confirm_panel = UITheme.make_panel("banner", 10)
	_confirm_panel.name = "ConfirmPanel"
	_confirm_panel.visible = false
	lv.add_child(_confirm_panel)
	var confirm_v := VBoxContainer.new()
	confirm_v.add_theme_constant_override("separation", 6)
	_confirm_panel.add_child(confirm_v)
	_confirm_message = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_confirm_message.name = "ConfirmMessage"
	confirm_v.add_child(_confirm_message)
	var confirm_row := HBoxContainer.new()
	confirm_row.alignment = BoxContainer.ALIGNMENT_END
	confirm_row.add_theme_constant_override("separation", 8)
	confirm_v.add_child(confirm_row)
	var cancel_btn := UITheme.make_button("Cancel", "secondary", Vector2(96.0, 36.0))
	cancel_btn.name = "CancelActionButton"
	cancel_btn.pressed.connect(_on_cancel_action)
	confirm_row.add_child(cancel_btn)
	_confirm_button = UITheme.make_button("Confirm", "danger", Vector2(132.0, 36.0))
	_confirm_button.name = "ConfirmActionButton"
	_confirm_button.pressed.connect(_on_confirm_action)
	confirm_row.add_child(_confirm_button)

	var local_note := UITheme.make_label(
		"Single local profile. No accounts, cloud, or telemetry.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	lv.add_child(local_note)

	var right := UITheme.make_panel("panel", 14)
	right.name = "DiagnosticsPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 7)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Diagnostics & Journal", "Local-only export", UITheme.COLOR_GOLD))

	_diagnostics_text = TextEdit.new()
	_diagnostics_text.name = "DiagnosticsText"
	_diagnostics_text.editable = false
	_diagnostics_text.custom_minimum_size = Vector2(0.0, 190.0)
	_diagnostics_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diagnostics_text.tooltip_text = "Read-only local diagnostics snapshot. Select and copy text if reporting an issue."
	rv.add_child(_diagnostics_text)

	var diag_actions := HBoxContainer.new()
	diag_actions.name = "DiagnosticsActions"
	diag_actions.add_theme_constant_override("separation", 8)
	rv.add_child(diag_actions)
	var refresh_btn := UITheme.make_button("Refresh", "secondary", Vector2(96.0, 38.0))
	refresh_btn.name = "RefreshButton"
	refresh_btn.tooltip_text = "Reload the local save status, journal and diagnostics snapshot."
	refresh_btn.pressed.connect(_on_refresh_pressed)
	diag_actions.add_child(refresh_btn)
	var export_btn := UITheme.make_button("Export Diagnostics", "primary", Vector2(180.0, 38.0))
	export_btn.name = "ExportDiagnosticsButton"
	export_btn.tooltip_text = "Write a local JSON diagnostics file on this PC. Nothing is uploaded."
	export_btn.pressed.connect(_on_export_diagnostics)
	diag_actions.add_child(export_btn)

	_export_status_label = UITheme.make_label(
		StoryCopy.DIAGNOSTICS_LOCAL_NOTE,
		UITheme.FONT_MICRO,
		UITheme.COLOR_MUTED,
		true
	)
	_export_status_label.name = "ExportStatusLabel"
	rv.add_child(_export_status_label)

	rv.add_child(UITheme.make_divider())
	rv.add_child(UITheme.make_section_header("Deployment Journal", "Recent local entries", UITheme.COLOR_GOLD))
	_journal_text = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_journal_text.name = "JournalText"
	_journal_text.custom_minimum_size = Vector2(0.0, 120.0)
	_journal_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(_journal_text)
	UITheme.play_entrance(root, 0.0, 0.18)


func _status_from_save() -> Dictionary:
	if GameState.save_service == null:
		return {}
	return GameState.save_service.save_status()


func _refresh() -> void:
	var status := _status_from_save()
	var save_abs := str(status.get("save_absolute", ""))
	var journal_abs := str(status.get("journal_absolute", ""))
	var latest_abs := str(status.get("latest_backup_absolute", ""))
	var latest_name := str(status.get("latest_backup", ""))
	if not latest_name.is_empty():
		latest_name = latest_name.get_file()
	var profile_id := ""
	var profile_dict: Variant = GameState.profile.get("profile", {})
	if typeof(profile_dict) == TYPE_DICTIONARY:
		profile_id = str((profile_dict as Dictionary).get("id", ""))
	var roster_names: Array[String] = []
	for merc in GameState.roster:
		roster_names.append("%s (%s)" % [merc.display_name(), merc.class_type.capitalize()])
	var roster_text := "none" if roster_names.is_empty() else ", ".join(roster_names)
	var lines: Array[String] = []
	lines.append("Profile ID: %s" % (profile_id if profile_id != "" else "(none)"))
	lines.append("Player: Level %d  |  XP %d  |  Roster %d / 3" % [GameState.player_level, GameState.player_xp, GameState.roster.size()])
	lines.append("Roster: %s" % roster_text)
	var last_result_text := "none yet"
	if GameState.last_result != "":
		last_result_text = GameState.last_result
		if GameState.last_result_cause != "":
			last_result_text += " (%s)" % GameState.last_result_cause
	lines.append("Last mission: %s" % last_result_text)
	lines.append("Save file: %s" % (save_abs if save_abs != "" else "(unavailable)"))
	lines.append("Journal file: %s" % (journal_abs if journal_abs != "" else "(unavailable)"))
	lines.append("Local backups: %d%s" % [
		int(status.get("backup_count", 0)),
		("  |  Latest: %s" % latest_name) if latest_name != "" else "",
	])
	if latest_abs != "":
		lines.append("Latest backup: %s" % latest_abs)
	lines.append("First-run tutorial: %s" % ("armed for next launch" if GameState.should_show_onboarding() else "set aside (replay from Field Manual)"))
	_summary_label.text = "\n".join(lines)

	var load_info: Dictionary = status.get("last_load", {}) if typeof(status.get("last_load", {})) == TYPE_DICTIONARY else {}
	var load_source := str(load_info.get("source", ""))
	var load_message := str(load_info.get("message", ""))
	var status_text := ""
	var status_color := UITheme.COLOR_SUCCESS
	if not _action_status_text.is_empty():
		status_text = _action_status_text
		status_color = UITheme.COLOR_SUCCESS if _action_status_ok else UITheme.COLOR_DANGER
	else:
		status_text = GameState.last_save_message
		if status_text.is_empty():
			status_text = "Local profile ready. Saves never leave this PC."
		if load_message != "":
			status_text += "\n" + load_message
		if load_source == "backup_recovered":
			status_color = UITheme.COLOR_WARNING
		elif load_source == "default":
			status_color = UITheme.COLOR_DANGER
		elif not GameState.last_save_ok:
			status_color = UITheme.COLOR_DANGER
	_save_status_label.text = status_text
	_save_status_label.add_theme_color_override("font_color", status_color)
	UITheme.restyle_panel(_status_panel, "alt", 9, status_color)

	if _restore_button != null:
		_restore_button.disabled = int(status.get("backup_count", 0)) <= 0
	if _delete_button != null:
		var has_any_save := bool(status.get("save_exists", false)) or bool(status.get("journal_exists", false)) or int(status.get("backup_count", 0)) > 0
		_delete_button.disabled = not has_any_save

	if _diagnostics_text != null:
		_diagnostics_text.text = JSON.stringify(GameState.build_diagnostics_report(), "  ", true)
	if _journal_text != null:
		_journal_text.text = GameState.journal_summary(10)


func _on_refresh_pressed() -> void:
	_action_status_text = ""
	_refresh()


func _on_save_now_pressed() -> void:
	var ok := GameState.save()
	_action_status_text = "Profile saved locally." if ok else "Save failed - check disk space or folder permissions."
	_action_status_ok = ok
	_refresh()


func _request_action(action: String) -> void:
	_pending_action = action
	var message := ""
	match action:
		"new_profile":
			message = "Start a new profile? The current save is archived as a local backup first. Roster, XP and journal start fresh; local settings are kept."
		"delete_profile":
			message = "Delete the local save, journal and all backups from this PC, then start a fresh profile? This cannot be undone."
		"restore_backup":
			message = "Restore the newest valid local backup? The current profile is replaced."
		"reset_tutorial":
			message = "Open the first-run field manual automatically again on the next launch?"
		_:
			message = "Confirm this action?"
	if _confirm_message != null:
		_confirm_message.text = message
	if _confirm_panel != null:
		_confirm_panel.visible = true
	UITheme.request_focus(_confirm_button)


func _on_cancel_action() -> void:
	_pending_action = ""
	if _confirm_panel != null:
		_confirm_panel.visible = false


func _on_confirm_action() -> void:
	var action := _pending_action
	_pending_action = ""
	if _confirm_panel != null:
		_confirm_panel.visible = false
	match action:
		"new_profile":
			var ok := GameState.new_profile(true)
			_action_status_text = "New profile created. Previous save archived as a local backup." if ok else "New profile failed - check disk space or folder permissions."
			_action_status_ok = ok
		"delete_profile":
			var ok := GameState.delete_profile(true)
			_action_status_text = "Local save deleted and a fresh profile started." if ok else "Delete failed - check file permissions."
			_action_status_ok = ok
		"restore_backup":
			var result: Dictionary = GameState.restore_latest_backup()
			_action_status_text = str(result.get("message", "Restore finished."))
			_action_status_ok = bool(result.get("ok", false))
		"reset_tutorial":
			GameState.reset_onboarding()
			_action_status_text = "First-run tutorial re-armed. It will open automatically on the next launch."
			_action_status_ok = true
		_:
			_action_status_text = ""
	_refresh()


func _on_export_diagnostics() -> void:
	var result: Dictionary = GameState.export_diagnostics()
	var ok := bool(result.get("ok", false))
	if _export_status_label != null:
		_export_status_label.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS if ok else UITheme.COLOR_DANGER)
		if ok:
			_export_status_label.text = "%s\n%s" % [
				str(result.get("message", "Diagnostics exported locally.")),
				str(result.get("absolute_path", "")),
			]
		else:
			_export_status_label.text = str(result.get("message", "Could not export diagnostics."))
	if _diagnostics_text != null and typeof(result.get("report")) == TYPE_DICTIONARY:
		_diagnostics_text.text = JSON.stringify(result["report"], "  ", true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
