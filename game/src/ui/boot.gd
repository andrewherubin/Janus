extends Control

## Main menu / boot screen.

const UpdaterLauncher = preload("res://game/src/ui/updater_launcher.gd")

const UPDATE_START_TIMEOUT_MS := 45000
const UPDATE_STALL_TIMEOUT_MS := 600000
const CHECK_TIMEOUT_MS := 60000
const UPDATE_POLL_INTERVAL := 0.5
const CHECK_POLL_INTERVAL := 0.25
const RELAUNCH_DELAY_SEC := 1.2

var _version_label: Label
var _status_label: Label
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


func _ready() -> void:
	print("Janus foundation booted.")
	_ensure_imported_models()
	_build_ui()
	_version_label.text = "Version: %s" % _local_version()
	_status_label.text = "Update status: not checked."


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
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.07, 1)
	add_child(bg)

	# subtle panel
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 56
	panel.offset_top = 42
	panel.offset_right = -56
	panel.offset_bottom = -42
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.10, 0.12, 0.10, 0.82)
	panel_style.border_color = Color(0.42, 0.47, 0.35, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(2)
	panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 28)
	panel.add_child(root)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	root.add_child(left)

	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		logo.custom_minimum_size = Vector2(160, 160)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		left.add_child(logo)

	var eyebrow := Label.new()
	eyebrow.text = "CO-OP MERCENARY OPERATIONS"
	eyebrow.add_theme_color_override("font_color", Color(0.63, 0.70, 0.52, 1))
	eyebrow.add_theme_font_size_override("font_size", 14)
	left.add_child(eyebrow)

	var title := Label.new()
	title.text = "JANUS"
	title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	title.add_theme_font_size_override("font_size", 72)
	left.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Historical extraction contracts. Persistent roster. Permadeath."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Color(0.80, 0.81, 0.77, 1))
	subtitle.add_theme_font_size_override("font_size", 20)
	left.add_child(subtitle)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 2)
	divider.color = Color(0.52, 0.47, 0.30, 0.9)
	left.add_child(divider)

	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.text = "Deploy into WWII-era contracts, secure objectives, survive contact, and extract alive. Your mercenaries persist between missions - if they die, they are gone."
	desc.add_theme_color_override("font_color", Color(0.72, 0.74, 0.69, 1))
	desc.add_theme_font_size_override("font_size", 15)
	left.add_child(desc)

	_version_label = Label.new()
	_version_label.add_theme_color_override("font_color", Color(0.72, 0.74, 0.78, 1))
	left.add_child(_version_label)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.66, 1))
	left.add_child(_status_label)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(320, 0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 12)
	root.add_child(right)

	var menu_title := Label.new()
	menu_title.text = "MAIN MENU"
	menu_title.add_theme_color_override("font_color", Color(0.90, 0.84, 0.60, 1))
	menu_title.add_theme_font_size_override("font_size", 20)
	right.add_child(menu_title)

	var gs := get_node_or_null("/root/GameState")
	var has_roster := gs != null and gs.get("roster") != null and not (gs.get("roster") as Array).is_empty()
	var play := _make_button("START HERE - Play / Hub" if not has_roster else "Play / Hub", true)
	play.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	right.add_child(play)

	var multi := _make_button("Multiplayer Lobby", false)
	multi.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
	right.add_child(multi)

	var settings := _make_button("Settings / Controls", false)
	settings.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/settings.tscn"))
	right.add_child(settings)

	_check_button = _make_button("Check for Updates", false)
	_check_button.pressed.connect(_on_check_updates_pressed)
	right.add_child(_check_button)

	_update_button = _make_button("Update & Restart", false)
	_update_button.disabled = true
	_update_button.pressed.connect(_on_update_pressed)
	right.add_child(_update_button)

	var quit := _make_button("Quit", false)
	quit.pressed.connect(func(): get_tree().quit())
	right.add_child(quit)

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint_text := "Tip: start in Hub, recruit a merc, then deploy from Armory."
	if not has_roster:
		hint_text = "START HERE: Click Play / Hub -> Recruit a mercenary -> Deploy."
	hint.text = hint_text
	hint.add_theme_color_override("font_color", Color(0.95, 0.90, 0.62, 1))
	right.add_child(hint)


func _make_button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 42)
	if primary:
		b.add_theme_color_override("font_color", Color(0.12, 0.12, 0.10, 1))
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.82, 0.74, 0.45, 1)
		style.set_corner_radius_all(2)
		style.set_content_margin_all(10)
		b.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate()
		hover.bg_color = Color(0.90, 0.82, 0.52, 1)
		b.add_theme_stylebox_override("hover", hover)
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
	var clean := message.strip_edges()
	if clean.is_empty():
		clean = "update failed."
	_status_label.text = "Update failed: %s" % clean
	_set_update_available(_update_available)
	_check_button.disabled = false


func _finish_update_done() -> void:
	_update_running = false
	_update_acknowledged = false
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
		"run_id": _update_run_id,
	}):
		_finish_update_error("could not write update status file.")
		return
	_status_label.text = "Update status: starting update..."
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
