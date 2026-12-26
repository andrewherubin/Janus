extends Control

## Main menu / boot screen.

var _version_label: Label
var _status_label: Label
var _check_button: Button
var _update_button: Button
var _update_running := false
var _update_status_file := ""
var _update_poll := 0.0
var _update_available := false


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


func _remote_version() -> String:
	if OS.get_name() != "Windows":
		return ""
	var out: Array = []
	var code := OS.execute("powershell.exe", ["-NoProfile", "-Command", "try { (Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/andrewherubin/Janus/main/VERSION').Content.Trim() } catch { '' }"], out, true, false)
	if code != 0 or out.is_empty():
		return ""
	return str(out[0]).strip_edges()


func _set_update_available(available: bool, button_text: String = "Update & Restart") -> void:
	_update_available = available
	if _update_button != null:
		_update_button.disabled = (not available) or _update_running
		_update_button.text = button_text


func _on_check_updates_pressed() -> void:
	_status_label.text = "Update status: checking..."
	_check_button.disabled = true
	_set_update_available(false)

	var local_v := _local_version()
	var local_v_file := _local_version_file()
	var remote_v := _remote_version()

	# Primary check: VERSION comparison (works for zip installs and git installs
	# that were updated via zip overlay).
	if not remote_v.is_empty():
		if remote_v == local_v_file:
			var sha := _git_output(["rev-parse", "--short", "HEAD"])
			if sha.is_empty():
				_status_label.text = "Update status: up to date (%s)." % local_v_file
			else:
				_status_label.text = "Update status: up to date (%s, %s)." % [local_v_file, sha]
			_set_update_available(false)
		else:
			_status_label.text = "Update status: update available. Local %s, latest %s." % [local_v_file, remote_v]
			_set_update_available(true, "Update & Restart")
		_check_button.disabled = false
		return

	# Fallback for git installs when VERSION endpoint is unavailable: compare SHAs.
	if _is_git_install():
		var fetch_out: Array = []
		var fetch_code := OS.execute("git", ["fetch", "--prune", "origin"], fetch_out, true, false)
		if fetch_code != 0:
			_status_label.text = "Update status: could not check online. Check your internet connection."
			_check_button.disabled = false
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
			_status_label.text = "Update status: could not determine local/remote version."
			_check_button.disabled = false
			return
		if local_sha == remote_sha:
			_status_label.text = "Update status: up to date (%s on %s)." % [local_sha, branch]
			_set_update_available(false)
		else:
			var counts := _git_output(["rev-list", "--left-right", "--count", "HEAD...%s" % remote_ref])
			_status_label.text = "Update status: update available. Local %s, remote %s (%s)." % [local_sha, remote_sha, counts]
			_set_update_available(true, "Update & Restart")
		_check_button.disabled = false
		return

	_status_label.text = "Update status: could not check online (version check unavailable)."
	_set_update_available(false)
	_check_button.disabled = false


func _process(delta: float) -> void:
	if not _update_running:
		return
	_update_poll -= delta
	if _update_poll > 0.0:
		return
	_update_poll = 0.5
	_poll_update_status()


func _poll_update_status() -> void:
	if _update_status_file == "" or not FileAccess.file_exists(_update_status_file):
		return
	var f := FileAccess.open(_update_status_file, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	# Strip UTF-8 BOM if present (Windows PowerShell 5.1 Set-Content -Encoding UTF8 writes BOM).
	if text.length() > 0 and text.unicode_at(0) == 0xFEFF:
		text = text.substr(1)
	text = text.strip_edges()
	if text == "":
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		# plain text fallback
		_status_label.text = "Update status: %s" % text
		if text.to_lower().find("update complete") != -1:
			_update_running = false
			_status_label.text = "Update complete. Restarting Janus..."
			await get_tree().create_timer(1.2).timeout
			_relaunch_game()
		return
	var d: Dictionary = parsed
	var msg := str(d.get("message", "Working..."))
	var state := str(d.get("state", "running"))
	_status_label.text = "Update status: %s" % msg
	if state == "error":
		_update_running = false
		_update_button.disabled = false
		_check_button.disabled = false
		_status_label.text = "Update failed: %s" % msg
	elif state == "done":
		_update_running = false
		_status_label.text = "Update complete. Restarting Janus..."
		await get_tree().create_timer(1.2).timeout
		_relaunch_game()


func _relaunch_game() -> void:
	var root := _project_root()
	var launcher := root.path_join("Play Janus.cmd")
	if OS.get_name() == "Windows" and FileAccess.file_exists(launcher):
		var win_launcher := launcher.replace("/", "\\")
		var win_root := root.replace("/", "\\")
		# Use PowerShell Start-Process for reliable relaunch with spaced paths.
		var ps_cmd := "Start-Process -FilePath '%s' -WorkingDirectory '%s'" % [win_launcher.replace("'", "''"), win_root.replace("'", "''")]
		var pid := OS.create_process("powershell.exe", PackedStringArray(["-NoProfile", "-Command", ps_cmd]), false)
		if pid <= 0:
			var pid2 := OS.create_process("cmd.exe", PackedStringArray(["/c", "start", "", win_launcher]), false)
			if pid2 <= 0:
				OS.shell_open(win_launcher)
		get_tree().quit()
		return
	# Dev/source fallback: relaunch current executable with same args
	var exe := OS.get_executable_path()
	var args := OS.get_cmdline_args()
	# If running under editor/runtime, at least reopen project
	if exe != "":
		OS.create_process(exe, args, false)
	get_tree().quit()


func _on_update_pressed() -> void:
	if _update_running:
		return
	if not _update_available:
		_status_label.text = "Update status: check for updates first."
		return
	var root := _project_root()
	var update_cmd := root.path_join("update.cmd")
	var update_ps1 := root.path_join("update.ps1")
	_update_status_file = root.path_join("update-status.json")
	# clear old status
	var wf := FileAccess.open(_update_status_file, FileAccess.WRITE)
	if wf != null:
		wf.store_string("{\"state\":\"running\",\"message\":\"Starting updater...\"}")
		wf.close()

	_status_label.text = "Update status: starting update..."
	_update_button.disabled = true
	_check_button.disabled = true
	_update_running = true
	_update_poll = 0.25

	if OS.get_name() == "Windows" and FileAccess.file_exists(update_ps1):
		var args := PackedStringArray([
			"-NoProfile", "-ExecutionPolicy", "Bypass",
			"-File", update_ps1,
			"-StatusFile", _update_status_file,
		])
		var pid := OS.create_process("powershell.exe", args, false)
		if pid <= 0:
			_update_running = false
			_update_button.disabled = not _update_available
			_check_button.disabled = false
			_status_label.text = "Update status: failed to launch updater."
			return
		_status_label.text = "Update status: updating... the game will restart automatically when finished."
		return

	if OS.get_name() == "Windows" and FileAccess.file_exists(update_cmd):
		# Fallback: launch cmd but still no manual restart message
		OS.create_process("cmd.exe", ["/c", "start", "", update_cmd], false)
		_status_label.text = "Update status: updater launched. Restart the game after it finishes."
		_update_running = false
		_update_button.disabled = not _update_available
		_check_button.disabled = false
		return

	var dev_py := root.path_join("tools").path_join("dev.py")
	if FileAccess.file_exists(dev_py):
		OS.create_process("python3", [dev_py, "update"], false)
		_status_label.text = "Update status: updater launched. Restart the game after it finishes."
		_update_running = false
		_update_button.disabled = not _update_available
		_check_button.disabled = false
		return

	_update_running = false
	_update_button.disabled = not _update_available
	_check_button.disabled = false
	_status_label.text = "Update status: no updater script found in %s." % root
