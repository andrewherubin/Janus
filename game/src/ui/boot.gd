extends Control

## Main menu / boot screen.

var _version_label: Label
var _status_label: Label
var _check_button: Button
var _update_button: Button


func _ready() -> void:
	print("Janus foundation booted.")
	_build_ui()
	_version_label.text = "Version: %s" % _local_version()
	_status_label.text = "Update status: not checked."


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

	var play := _make_button("Play / Hub", true)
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

	_update_button = _make_button("Update Game", false)
	_update_button.pressed.connect(_on_update_pressed)
	right.add_child(_update_button)

	var quit := _make_button("Quit", false)
	quit.pressed.connect(func(): get_tree().quit())
	right.add_child(quit)

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint_text := "Tip: start in Hub, recruit a merc, then deploy from Armory."
	if Engine.has_singleton("GameState") == false:
		pass
	# GameState autoload is available as /root/GameState
	var gs := get_node_or_null("/root/GameState")
	if gs != null and gs.get("roster") != null and (gs.get("roster") as Array).is_empty():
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


func _local_version() -> String:
	var version_path := ProjectSettings.globalize_path("res://VERSION")
	var version := "dev"
	if FileAccess.file_exists(version_path):
		var file := FileAccess.open(version_path, FileAccess.READ)
		if file != null:
			version = file.get_as_text().strip_edges()
			file.close()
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


func _on_check_updates_pressed() -> void:
	_status_label.text = "Update status: checking..."
	_check_button.disabled = true
	if _is_git_install():
		var fetch_out: Array = []
		var fetch_code := OS.execute("git", ["fetch", "--prune", "origin"], fetch_out, true, false)
		if fetch_code != 0:
			_status_label.text = "Update status: could not reach origin. Check your internet connection."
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
		else:
			var counts := _git_output(["rev-list", "--left-right", "--count", "HEAD...%s" % remote_ref])
			_status_label.text = (
				"Update status: update available. Local %s, remote %s (%s). Use Update Game."
				% [local_sha, remote_sha, counts]
			)
		_check_button.disabled = false
		return

	# Zip/install build: compare VERSION file.
	var local_v := _local_version()
	var remote_v := _remote_version()
	if remote_v.is_empty():
		_status_label.text = "Update status: could not check online. You can still press Update Game."
	elif remote_v == local_v:
		_status_label.text = "Update status: up to date (%s)." % local_v
	else:
		_status_label.text = "Update status: update available. Local %s, latest %s. Use Update Game." % [local_v, remote_v]
	_check_button.disabled = false


func _on_update_pressed() -> void:
	_status_label.text = "Update status: launching updater..."
	var root := _project_root()
	var update_cmd := root.path_join("update.cmd")
	var update_ps1 := root.path_join("update.ps1")

	if OS.get_name() == "Windows":
		if FileAccess.file_exists(update_cmd):
			OS.create_process("cmd.exe", ["/c", "start", "Janus Update", "/D", root, update_cmd], true)
			_status_label.text = ("Update status: updater launched in a new window. Restart the game after it finishes.")
			return
		if FileAccess.file_exists(update_ps1):
			OS.create_process(
				"cmd.exe",
				[
					"/c",
					"start",
					"Janus Update",
					"/D",
					root,
					"powershell.exe",
					"-NoProfile",
					"-ExecutionPolicy",
					"Bypass",
					"-File",
					update_ps1
				],
				true
			)
			_status_label.text = ("Update status: updater launched. Restart the game after it finishes.")
			return

	var dev_py := root.path_join("tools").path_join("dev.py")
	if FileAccess.file_exists(dev_py):
		OS.create_process("python3", [dev_py, "update"], true)
		_status_label.text = "Update status: updater launched. Restart the game after it finishes."
		return

	_status_label.text = "Update status: no updater script found in %s." % root
