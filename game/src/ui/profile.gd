extends Control

## Local-only profile, save/backup management, journal and diagnostics screen.
## Compact record sheet with concise local status and actions.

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
	UITheme.add_backdrop(self, "utility")
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "ProfileRoot"
	root.add_theme_constant_override("separation", 7)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		EraContext.copy(GameState.active_era_id(), "company_name", "JANUS COMPANY").to_upper() + " // RECORDS",
		"Profile",
		""
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back", "secondary", Vector2(82.0, 32.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	hub_btn.tooltip_text = "Back to Command"
	hub_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/hub.tscn"))
	header_right.add_child(hub_btn)
	var menu_btn := UITheme.make_button("Main Menu", "ghost", Vector2(88.0, 32.0))
	menu_btn.name = "MainMenuButton"
	menu_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	menu_btn.tooltip_text = "Main menu"
	menu_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_btn)

	var body := HBoxContainer.new()
	body.name = "ProfileBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	root.add_child(body)

	var left := UITheme.make_field_sheet("board", 18)
	left.name = "LocalProfilePanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var left_head := HBoxContainer.new()
	left_head.add_theme_constant_override("separation", 5)
	lv.add_child(left_head)
	var rec_glyph := UITheme.make_glyph("profile", 16.0, UITheme.COLOR_BRASS_PALE, 0.9)
	rec_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_head.add_child(rec_glyph)
	var rec_title := UITheme.make_label("LOCAL PROFILE", UITheme.FONT_HEADING, UITheme.COLOR_GOLD, false)
	rec_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_head.add_child(rec_title)
	_summary_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_summary_label.name = "ProfileSummaryLabel"
	_summary_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_summary_label.add_theme_constant_override("line_spacing", 2)
	lv.add_child(_summary_label)

	_status_panel = UITheme.make_panel("alt", 7)
	_status_panel.name = "SaveStatusPanel"
	lv.add_child(_status_panel)
	_save_status_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_save_status_label.name = "SaveStatusLabel"
	_status_panel.add_child(_save_status_label)

	var save_row := HBoxContainer.new()
	save_row.name = "ProfileActionRow"
	save_row.add_theme_constant_override("separation", 6)
	lv.add_child(save_row)
	var save_btn := UITheme.make_button("SAVE", "secondary", Vector2(0.0, 32.0))
	save_btn.name = "SaveNowButton"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	save_btn.tooltip_text = "Write local save"
	save_btn.pressed.connect(_on_save_now_pressed)
	save_row.add_child(save_btn)
	_restore_button = UITheme.make_button("RESTORE", "secondary", Vector2(0.0, 32.0))
	_restore_button.name = "RestoreBackupButton"
	_restore_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_restore_button.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_restore_button.tooltip_text = "Restore newest local backup"
	_restore_button.pressed.connect(func() -> void: _request_action("restore_backup"))
	save_row.add_child(_restore_button)

	var save_row2 := HBoxContainer.new()
	save_row2.name = "ProfileActionRow2"
	save_row2.add_theme_constant_override("separation", 6)
	lv.add_child(save_row2)
	var new_btn := UITheme.make_button("NEW PROFILE", "secondary", Vector2(0.0, 32.0))
	new_btn.name = "NewProfileButton"
	new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	new_btn.tooltip_text = "Archive current save and start fresh"
	new_btn.pressed.connect(func() -> void: _request_action("new_profile"))
	save_row2.add_child(new_btn)
	var delete_btn := UITheme.make_button("DELETE SAVE", "danger", Vector2(0.0, 32.0))
	delete_btn.name = "DeleteProfileButton"
	delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	delete_btn.tooltip_text = "Delete save, journal and backups"
	delete_btn.pressed.connect(func() -> void: _request_action("delete_profile"))
	save_row2.add_child(delete_btn)
	_delete_button = delete_btn

	var reset_tutorial_btn := UITheme.make_button("REPLAY TUTORIAL", "ghost", Vector2(0.0, 30.0))
	reset_tutorial_btn.name = "ResetTutorialButton"
	reset_tutorial_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_tutorial_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	reset_tutorial_btn.tooltip_text = "Show first-run tutorial again"
	reset_tutorial_btn.pressed.connect(func() -> void: _request_action("reset_tutorial"))
	lv.add_child(reset_tutorial_btn)

	_confirm_panel = UITheme.make_panel("banner", 8)
	_confirm_panel.name = "ConfirmPanel"
	_confirm_panel.visible = false
	lv.add_child(_confirm_panel)
	var confirm_v := VBoxContainer.new()
	confirm_v.add_theme_constant_override("separation", 5)
	_confirm_panel.add_child(confirm_v)
	_confirm_message = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_confirm_message.name = "ConfirmMessage"
	confirm_v.add_child(_confirm_message)
	var confirm_row := HBoxContainer.new()
	confirm_row.alignment = BoxContainer.ALIGNMENT_END
	confirm_row.add_theme_constant_override("separation", 6)
	confirm_v.add_child(confirm_row)
	var cancel_btn := UITheme.make_button("CANCEL", "secondary", Vector2(86.0, 30.0))
	cancel_btn.name = "CancelActionButton"
	cancel_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	cancel_btn.pressed.connect(_on_cancel_action)
	confirm_row.add_child(cancel_btn)
	_confirm_button = UITheme.make_button("CONFIRM", "danger", Vector2(94.0, 30.0))
	_confirm_button.name = "ConfirmActionButton"
	_confirm_button.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	_confirm_button.pressed.connect(_on_confirm_action)
	confirm_row.add_child(_confirm_button)

	var spacer_left := Control.new()
	spacer_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(spacer_left)
	var local_note := UITheme.make_label("LOCAL ONLY · SAVE V4 · NO TELEMETRY", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	local_note.name = "ProfileLocalNote"
	lv.add_child(local_note)

	var right := UITheme.make_field_sheet("board", 18)
	right.name = "DiagnosticsPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	var diag_head := HBoxContainer.new()
	diag_head.add_theme_constant_override("separation", 5)
	rv.add_child(diag_head)
	var diag_glyph := UITheme.make_glyph("gear", 16.0, UITheme.COLOR_BRASS_PALE, 0.9)
	diag_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diag_head.add_child(diag_glyph)
	var diag_title := UITheme.make_label("DIAGNOSTICS & JOURNAL", UITheme.FONT_HEADING, UITheme.COLOR_GOLD, false)
	diag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diag_head.add_child(diag_title)

	_diagnostics_text = TextEdit.new()
	_diagnostics_text.name = "DiagnosticsText"
	_diagnostics_text.editable = false
	_diagnostics_text.custom_minimum_size = Vector2(0.0, 170.0)
	_diagnostics_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diagnostics_text.tooltip_text = "Read-only local diagnostics"
	rv.add_child(_diagnostics_text)

	var diag_actions := HBoxContainer.new()
	diag_actions.name = "DiagnosticsActions"
	diag_actions.add_theme_constant_override("separation", 6)
	rv.add_child(diag_actions)
	var refresh_btn := UITheme.make_button("REFRESH", "secondary", Vector2(82.0, 32.0))
	refresh_btn.name = "RefreshButton"
	refresh_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	refresh_btn.tooltip_text = "Reload status and diagnostics"
	refresh_btn.pressed.connect(_on_refresh_pressed)
	diag_actions.add_child(refresh_btn)
	var export_btn := UITheme.make_button("EXPORT DIAGNOSTICS", "primary", Vector2(0.0, 32.0))
	export_btn.name = "ExportDiagnosticsButton"
	export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	export_btn.tooltip_text = "Save local JSON report"
	export_btn.pressed.connect(_on_export_diagnostics)
	diag_actions.add_child(export_btn)

	_export_status_label = UITheme.make_label(
		"LOCAL ONLY · NO UPLOAD",
		UITheme.FONT_MICRO,
		UITheme.COLOR_MUTED,
		true
	)
	_export_status_label.name = "ExportStatusLabel"
	rv.add_child(_export_status_label)

	rv.add_child(UITheme.make_divider())
	var journal_head := HBoxContainer.new()
	journal_head.add_theme_constant_override("separation", 5)
	rv.add_child(journal_head)
	var journal_glyph := UITheme.make_glyph("manual", 15.0, UITheme.COLOR_BRASS_PALE, 0.9)
	journal_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	journal_head.add_child(journal_glyph)
	journal_head.add_child(UITheme.make_label("JOURNAL", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_journal_text = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_journal_text.name = "JournalText"
	_journal_text.custom_minimum_size = Vector2(0.0, 110.0)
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
	var latest_abs := str(status.get("latest_backup_absolute", ""))
	var company_map := GameState.company()
	var profile_id := str(company_map.get("id", ""))
	var roster_names: Array[String] = []
	for person in GameState.roster_dicts():
		if typeof(person) != TYPE_DICTIONARY:
			continue
		var person_map: Dictionary = person as Dictionary
		roster_names.append("%s (%s)" % [
			MercenaryData.display_name_from(person_map),
			CompanyDisplay.signature_label(person_map),
		])
	var roster_text := "none" if roster_names.is_empty() else ", ".join(roster_names)
	var last_result_text := "none"
	if GameState.last_result != "":
		last_result_text = GameState.last_result
		if GameState.last_result_cause != "":
			last_result_text += " - %s" % GameState.last_result_cause
	var backup_count := int(status.get("backup_count", 0))
	var lines: Array[String] = []
	lines.append("COMPANY  %s" % (profile_id if profile_id != "" else "-"))
	lines.append("SCHEMA  v4 janus-company-v1 · era %s · seed %d" % [GameState.active_era_id(), GameState.company_seed()])
	lines.append("LEDGER  £%d · cycle %d · settled %d" % [
		GameState.company_funds(), GameState.company_cycle(), int(company_map.get("contracts_settled", 0)),
	])
	lines.append("ROSTER  %d/%d - %s" % [GameState.roster_dicts().size(), GameState.max_roster_size(), roster_text])
	lines.append("DRAFT  %d waiting · NOTICE %s" % [
		GameState.intake_candidates().size(), str(GameState.notice_state().get("tier", "none")) if bool(GameState.notice_state().get("used", false)) else "unused",
	])
	lines.append("HALL  %d Legends · %d Veterans · %d Roll of Honour" % [
		GameState.hall_of_fame().size(), GameState.veterans().size(), GameState.memorial().size(),
	])
	lines.append("LEGACY  £%d fund (%s) · fixtures %d" % [
		GameState.benevolent_fund_total(), GameState.patron_tier(), GameState.legacy_fixtures().size(),
	])
	lines.append("LAST  %s" % last_result_text)
	lines.append("SAVE  %s" % (save_abs if save_abs != "" else "-"))
	lines.append("JOURNAL  %d entries" % GameState.company_journal_entries().size())
	lines.append("BACKUPS  %d" % backup_count)
	if latest_abs != "":
		lines.append("LATEST  %s" % latest_abs)
	lines.append("TUTORIAL  %s" % ("ARMED" if GameState.should_show_onboarding() else "SET ASIDE"))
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
			status_text = "Local company save ready"
		if load_message != "":
			status_text += "\n" + load_message
		if load_source == "backup_recovered":
			status_color = UITheme.COLOR_WARNING
		elif load_source == "default":
			status_color = UITheme.COLOR_DANGER
		elif not GameState.last_save_ok:
			status_color = UITheme.COLOR_DANGER
	_save_status_label.text = status_text
	_save_status_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(status_color))
	UITheme.restyle_panel(_status_panel, "alt", 7, status_color)

	if _restore_button != null:
		_restore_button.disabled = backup_count <= 0
	if _delete_button != null:
		var has_any_save := bool(status.get("save_exists", false)) or bool(status.get("journal_exists", false)) or backup_count > 0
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
	_action_status_text = "Saved locally" if ok else "Save failed"
	_action_status_ok = ok
	_refresh()


func _request_action(action: String) -> void:
	_pending_action = action
	var message := ""
	match action:
		"new_profile":
			message = "Start a fresh v4 company profile? The current v4 save is archived as a local backup; older saves are hard-reset."
		"delete_profile":
			message = "Delete local company save, journal and backups? This cannot be undone."
		"restore_backup":
			message = "Restore newest valid v4 local backup?"
		"reset_tutorial":
			message = "Open first-run field manual automatically again?"
		_:
			message = "Confirm?"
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
			_action_status_text = "New profile created · previous save archived" if ok else "New profile failed"
			_action_status_ok = ok
		"delete_profile":
			var ok := GameState.delete_profile(true)
			_action_status_text = "Local save deleted" if ok else "Delete failed"
			_action_status_ok = ok
		"restore_backup":
			var result: Dictionary = GameState.restore_latest_backup()
			_action_status_text = str(result.get("message", "Restore finished"))
			_action_status_ok = bool(result.get("ok", false))
		"reset_tutorial":
			GameState.reset_onboarding()
			_action_status_text = "Tutorial re-armed"
			_action_status_ok = true
		_:
			_action_status_text = ""
	_refresh()


func _on_export_diagnostics() -> void:
	var result: Dictionary = GameState.export_diagnostics()
	var ok := bool(result.get("ok", false))
	if _export_status_label != null:
		_export_status_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS if ok else UITheme.COLOR_DANGER))
		if ok:
			_export_status_label.text = "%s\n%s" % [
				str(result.get("message", "Diagnostics exported locally.")),
				str(result.get("absolute_path", "")),
			]
		else:
			_export_status_label.text = str(result.get("message", "Export failed"))
	if _diagnostics_text != null and typeof(result.get("report")) == TYPE_DICTIONARY:
		_diagnostics_text.text = JSON.stringify(result["report"], "  ", true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
