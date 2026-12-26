extends Control

## Janus boot screen (foundation vertical-slice shell).
## Shows version/update controls and entry points while the playable mission loop is built.

@onready var _version_label: Label = %VersionLabel
@onready var _status_label: Label = %UpdateStatus
@onready var _check_button: Button = %CheckUpdatesButton
@onready var _update_button: Button = %UpdateButton


func _ready() -> void:
	print("Janus foundation booted.")
	_add_logo()
	_version_label.text = "Version: %s" % _local_version()
	_status_label.text = "Update status: not checked."
	_check_button.pressed.connect(_on_check_updates_pressed)
	_update_button.pressed.connect(_on_update_pressed)
	_add_play_button()


func _add_logo() -> void:
	var tex := load("res://game/assets/logo.svg")
	if tex == null:
		return
	var logo := TextureRect.new()
	logo.texture = tex
	logo.custom_minimum_size = Vector2(140, 140)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if _version_label != null and _version_label.get_parent() != null:
		var parent := _version_label.get_parent()
		parent.add_child(logo)
		parent.move_child(logo, 0)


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


func _add_play_button() -> void:
	var play := Button.new()
	play.text = "Play (Hub)"
	play.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	var row := get_node_or_null("%VersionLabel")
	if row != null and row.get_parent() != null:
		row.get_parent().add_child(play)
		row.get_parent().move_child(play, row.get_index() + 1)
