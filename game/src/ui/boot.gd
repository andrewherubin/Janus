extends Control

## Main menu / boot screen.

const UpdaterLauncher = preload("res://game/src/ui/updater_launcher.gd")
const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")

const UPDATE_START_TIMEOUT_MS := 45000
const UPDATE_STALL_TIMEOUT_MS := 600000
const CHECK_TIMEOUT_MS := 60000
const UPDATE_POLL_INTERVAL := 0.5
const CHECK_POLL_INTERVAL := 0.25
const RELAUNCH_DELAY_SEC := 1.2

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
	_version_label.text = "Version: %s" % _local_version()
	_status_label.text = "Update status: not checked."
	_refresh_legacy_launcher_once()
	UITheme.request_focus(find_child("PlayButton", true, false) as Control)
	_maybe_show_first_run_onboarding()


func _ensure_imported_models() -> void:
	# Fresh installs and installs updated by an older updater may not have run
	# Godot's import step after new OBJ/MTL assets arrived. Import them once.
	var sentinel := "res://game/assets/models/rifle_m24.obj"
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


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)
	var panel := UITheme.make_panel("hero", 20)
	panel.name = "BootMainPanel"
	margin.add_child(panel)

	var root := HBoxContainer.new()
	root.name = "BootLayout"
	root.add_theme_constant_override("separation", UITheme.SPACE_LG)
	panel.add_child(root)

	# Left: brand, pitch, version/status and updater controls
	var left := VBoxContainer.new()
	left.name = "BootBrandColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.25
	left.add_theme_constant_override("separation", 8)
	root.add_child(left)

	var brand_row := HBoxContainer.new()
	brand_row.name = "BootBrandRow"
	brand_row.add_theme_constant_override("separation", 14)
	left.add_child(brand_row)

	var logo_frame := PanelContainer.new()
	logo_frame.name = "BootLogoFrame"
	logo_frame.custom_minimum_size = Vector2(92.0, 92.0)
	logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo_style := UITheme.panel_box(Color(0.070, 0.085, 0.072, 0.97), UITheme.COLOR_BRASS_PALE, 1, 9, 10)
	logo_style.border_width_top = 2
	logo_style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	logo_style.shadow_size = 8
	logo_style.shadow_offset = Vector2(0.0, 3.0)
	logo_frame.add_theme_stylebox_override("panel", logo_style)
	brand_row.add_child(logo_frame)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "BootLogo"
		logo.texture = logo_tex as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(70.0, 70.0)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_frame.add_child(logo)
	else:
		var fallback_emblem := UITheme.make_emblem(70.0, UITheme.COLOR_GOLD, 0.9)
		fallback_emblem.name = "BootLogo"
		logo_frame.add_child(fallback_emblem)

	var brand_text := VBoxContainer.new()
	brand_text.name = "BootBrandText"
	brand_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_text.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_text.add_theme_constant_override("separation", 0)
	brand_row.add_child(brand_text)

	var eyebrow := UITheme.make_label(StoryCopy.BOOT_EYEBROW, UITheme.FONT_SMALL, UITheme.COLOR_BRASS_PALE, false)
	eyebrow.name = "BootEyebrow"
	brand_text.add_child(eyebrow)
	var title := UITheme.make_label("JANUS", 52, UITheme.COLOR_GOLD, false)
	title.name = "BootTitle"
	brand_text.add_child(title)
	var subtitle := UITheme.make_label(StoryCopy.BOOT_SUBTITLE, 15, UITheme.COLOR_TEXT, true)
	brand_text.add_child(subtitle)

	var tags := HBoxContainer.new()
	tags.name = "BootTags"
	tags.add_theme_constant_override("separation", 6)
	left.add_child(tags)
	for tag in StoryCopy.BOOT_TAGS:
		var chip := UITheme.make_chip(str(tag), UITheme.COLOR_BRASS_PALE, false)
		chip.name = "BootTag_%s" % str(tag).to_lower().replace(" ", "_")
		tags.add_child(chip)

	var divider := UITheme.make_divider(Color(0.55, 0.48, 0.29, 0.85), 2)
	left.add_child(divider)

	var desc := UITheme.make_label(
		StoryCopy.BOOT_DESCRIPTION,
		UITheme.FONT_BODY,
		UITheme.COLOR_MUTED,
		true
	)
	left.add_child(desc)

	var meta_panel := UITheme.make_panel("alt", 10)
	meta_panel.name = "UpdaterPanel"
	left.add_child(meta_panel)
	var meta_v := VBoxContainer.new()
	meta_v.add_theme_constant_override("separation", 4)
	meta_panel.add_child(meta_v)
	var meta_title_row := UITheme.make_section_header("Build & Updater", "NO TELEMETRY", UITheme.COLOR_BRASS_PALE)
	meta_v.add_child(meta_title_row)
	_version_label = UITheme.make_label("", UITheme.FONT_SMALL, Color(0.82, 0.84, 0.78, 1.0), true)
	_version_label.name = "VersionLabel"
	meta_v.add_child(_version_label)
	_status_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_status_label.name = "UpdateStatusLabel"
	meta_v.add_child(_status_label)
	_update_progress = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_GOLD, 18.0)
	_update_progress.name = "UpdateProgressBar"
	_update_progress.show_percentage = true
	_update_progress.visible = false
	meta_v.add_child(_update_progress)

	_check_button = _make_button("Check for Updates", false)
	_check_button.name = "CheckUpdatesButton"
	_check_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_check_button.custom_minimum_size = Vector2(0.0, 36.0)
	_check_button.tooltip_text = "Check VERSION and remote commits for a newer build."
	_check_button.pressed.connect(_on_check_updates_pressed)
	_update_button = _make_button("Update & Restart", false)
	_update_button.name = "UpdateRestartButton"
	_update_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_button.custom_minimum_size = Vector2(0.0, 36.0)
	_update_button.tooltip_text = "Download, apply and relaunch when an update is available."
	_update_button.disabled = true
	_update_button.pressed.connect(_on_update_pressed)
	var updater_actions := HBoxContainer.new()
	updater_actions.name = "UpdaterActions"
	updater_actions.add_theme_constant_override("separation", 8)
	updater_actions.add_child(_check_button)
	updater_actions.add_child(_update_button)
	meta_v.add_child(updater_actions)

	var has_roster := not GameState.roster.is_empty()
	var left_spacer := Control.new()
	left_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(left_spacer)
	var hint_panel := UITheme.make_panel("rail", 10)
	hint_panel.name = "BootStartHintPanel"
	var hint_text := "Tip: Command Post flow - Deploy lock-in -> Contracts -> Armory -> mission."
	if not has_roster:
		hint_text = "START HERE: Play / Command -> Recruit a mercenary -> lock in on Deploy."
	var hint := UITheme.make_label(hint_text, UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT, true)
	hint.name = "StartHint"
	hint_panel.add_child(hint)
	left.add_child(hint_panel)

	# Middle: active operative showcase
	var middle := VBoxContainer.new()
	middle.name = "BootOperativeColumn"
	middle.custom_minimum_size = Vector2(250.0, 0.0)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_stretch_ratio = 0.82
	middle.add_theme_constant_override("separation", 0)
	root.add_child(middle)
	var operative_panel := UITheme.make_panel("panel", 12)
	operative_panel.name = "BootOperativePanel"
	operative_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(operative_panel)
	var op_v := VBoxContainer.new()
	op_v.add_theme_constant_override("separation", 7)
	operative_panel.add_child(op_v)
	var op_header := HBoxContainer.new()
	op_header.add_theme_constant_override("separation", 8)
	op_v.add_child(op_header)
	var op_title := UITheme.make_section_header("Active Operative", "SHOWROOM", UITheme.COLOR_GOLD)
	op_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	op_header.add_child(op_title)
	var active_merc: MercenaryData = GameState.get_active_merc()
	var boot_preview := MercenaryModelPreview.new()
	boot_preview.name = "BootModelPreview"
	boot_preview.custom_minimum_size = Vector2(0.0, 220.0)
	boot_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	op_v.add_child(boot_preview)
	var operative_stage := UITheme.make_panel("alt", 9)
	operative_stage.name = "BootOperativeStage"
	op_v.add_child(operative_stage)
	var op_summary := UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	op_summary.name = "BootOperativeSummary"
	operative_stage.add_child(op_summary)
	if active_merc != null:
		boot_preview.visible = true
		boot_preview.set_merc(active_merc)
		op_summary.text = "%s\n%s  |  Level %d" % [
			active_merc.display_name(),
			IdentityRules.role_title(active_merc.class_type),
			active_merc.level,
		]
	else:
		boot_preview.visible = false
		boot_preview.set_merc(null)
		op_summary.text = "No active mercenary yet.\nOpen the Command Post to recruit your first operative."

	# Right: main menu
	var right_panel := UITheme.make_panel("modal", 16)
	right_panel.name = "BootMenuPanel"
	right_panel.custom_minimum_size = Vector2(304.0, 0.0)
	root.add_child(right_panel)
	var right := VBoxContainer.new()
	right.name = "BootMenu"
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 9)
	right_panel.add_child(right)

	var menu_kicker := UITheme.make_label("COMMAND POST", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	menu_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(menu_kicker)
	var menu_title := UITheme.make_label("MAIN MENU", UITheme.FONT_HEADING, UITheme.COLOR_GOLD, false)
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(menu_title)
	right.add_child(UITheme.make_divider(Color(0.52, 0.45, 0.27, 0.75)))

	var play := _make_button("START HERE - Play / Command" if not has_roster else "Play / Command", true)
	play.name = "PlayButton"
	play.custom_minimum_size = Vector2(280.0, 50.0)
	play.tooltip_text = "Open the tabbed command post: Deploy, Mercenaries, Recruit, Contracts, Armory and Multiplayer."
	play.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/hub.tscn"))
	right.add_child(play)

	var multi := _make_button("Multiplayer Lobby", false)
	multi.name = "LobbyButton"
	multi.tooltip_text = "Host or join a LAN co-op session."
	multi.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/lobby.tscn"))
	right.add_child(multi)

	var settings := _make_button("Settings / Controls", false)
	settings.name = "SettingsButton"
	settings.tooltip_text = "Review controls and tune local preferences."
	settings.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/settings.tscn"))
	right.add_child(settings)

	var field_manual := _make_button("Field Manual / Training", false)
	field_manual.name = "FieldManualButton"
	field_manual.tooltip_text = "Replay the Janus field manual: controls, aiming, revive, extraction and permadeath."
	field_manual.pressed.connect(func() -> void: _open_onboarding(true))
	right.add_child(field_manual)

	var profile_btn := _make_button("Profile / Saves & Diagnostics", false)
	profile_btn.name = "ProfileButton"
	profile_btn.tooltip_text = "Manage the local profile, backups, journal and diagnostics."
	profile_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/profile.tscn"))
	right.add_child(profile_btn)

	var menu_divider := UITheme.make_divider()
	right.add_child(menu_divider)

	var quit := _make_button("Quit", false)
	quit.name = "QuitButton"
	quit.custom_minimum_size = Vector2(280.0, 40.0)
	UITheme.style_button(quit, "ghost")
	quit.tooltip_text = "Close Janus."
	quit.pressed.connect(func(): get_tree().quit())
	right.add_child(quit)

	var footer := UITheme.make_label("Local saves only. No telemetry. Zero recurring cost.", UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(footer)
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


func _make_button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280.0, 42.0)
	UITheme.style_button(b, "primary" if primary else "secondary")
	return b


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
	_status_label.text = "Update status: checking..."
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
