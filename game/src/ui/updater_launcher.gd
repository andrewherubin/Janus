class_name UpdaterLauncher
extends RefCounted

## Pure helpers for the boot-screen updater: hidden Windows launcher argument
## construction, status file parsing, and update-check result formatting.

const HIDDEN_LAUNCHER_FILE := "launch-hidden.vbs"
const DEFAULT_UPDATE_BUTTON := "Update & Restart"


static func windows_path(path: String) -> String:
	var normalized := path.replace("/", "\\")
	while normalized.length() > 3 and normalized.ends_with("\\"):
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized


static func build_hidden_launch_args(vbs_path: String, target: String, target_args: PackedStringArray) -> PackedStringArray:
	var args := PackedStringArray([
		"//B",
		"//Nologo",
		windows_path(vbs_path),
		_target_path(target),
	])
	for arg in target_args:
		args.append(arg)
	return args


static func _target_path(target: String) -> String:
	if target.contains("\\") or target.contains("/"):
		return windows_path(target)
	return target


static func build_powershell_update_args(
	ps1_path: String,
	status_file: String,
	project_root: String,
	run_id: String,
	check_only: bool
) -> PackedStringArray:
	var args := PackedStringArray([
		"-NoLogo",
		"-NoProfile",
		"-NonInteractive",
		"-WindowStyle",
		"Hidden",
		"-ExecutionPolicy",
		"Bypass",
		"-File",
		windows_path(ps1_path),
		"-StatusFile",
		windows_path(status_file),
		"-ProjectRoot",
		windows_path(project_root),
		"-RunId",
		run_id,
	])
	if check_only:
		args.append("-CheckOnly")
	return args


static func build_powershell_refresh_args(ps1_path: String, project_root: String) -> PackedStringArray:
	return PackedStringArray([
		"-NoLogo",
		"-NoProfile",
		"-NonInteractive",
		"-WindowStyle",
		"Hidden",
		"-ExecutionPolicy",
		"Bypass",
		"-File",
		windows_path(ps1_path),
		"-ProjectRoot",
		windows_path(project_root),
		"-RefreshShortcutOnly",
	])


static func launcher_needs_shortcut_refresh(wrapper_text: String) -> bool:
	var trimmed := wrapper_text.strip_edges()
	if trimmed.is_empty():
		return false
	if trimmed.contains("launch.vbs") or trimmed.contains("launch.cmd"):
		return false
	return true


static func progress_percent(data: Dictionary, fallback_value: int = 0) -> int:
	var value := clampi(fallback_value, 0, 100)
	if not data.has("progress"):
		return value
	var raw: Variant = data.get("progress")
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return value
	return clampi(int(raw), 0, 100)


static func parse_status_text(text: String, expected_run_id: String) -> Dictionary:
	var cleaned := text
	if cleaned.length() > 0 and cleaned.unicode_at(0) == 0xFEFF:
		cleaned = cleaned.substr(1)
	cleaned = cleaned.strip_edges()
	if cleaned.is_empty():
		return _status_failure("empty")
	var json := JSON.new()
	if json.parse(cleaned) != OK:
		return _status_failure("invalid")
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return _status_failure("invalid")
	var data: Dictionary = parsed
	var run_id := str(data.get("run_id", ""))
	if not expected_run_id.is_empty() and run_id != expected_run_id:
		return {
			"ok": false,
			"reason": "stale",
			"state": "",
			"message": "",
			"phase": "",
			"run_id": run_id,
			"data": data,
		}
	return {
		"ok": true,
		"reason": "",
		"state": str(data.get("state", "running")).to_lower(),
		"message": str(data.get("message", "Working...")),
		"phase": str(data.get("phase", "")),
		"run_id": run_id,
		"data": data,
	}


static func _status_failure(reason: String) -> Dictionary:
	return {
		"ok": false,
		"reason": reason,
		"state": "",
		"message": "",
		"phase": "",
		"run_id": "",
		"data": {},
	}


static func _behind_count(counts: String) -> int:
	var trimmed := counts.strip_edges()
	if trimmed.is_empty():
		return -1
	var parts := trimmed.split("\t", false)
	if parts.size() < 2:
		parts = trimmed.split(" ", false)
	if parts.size() < 2:
		return -1
	return int(parts[1])


static func format_check_outcome(local_version: String, local_sha: String, result: Dictionary) -> Dictionary:
	var mode := str(result.get("mode", ""))
	if mode == "version":
		var remote_version := str(result.get("remote_version", "")).strip_edges()
		if remote_version.is_empty():
			return _check_outcome(false, false, "could not check online (version check unavailable).")
		if remote_version == local_version:
			var git_local := str(result.get("local_sha", "")).strip_edges()
			var git_remote := str(result.get("remote_sha", "")).strip_edges()
			var git_branch := str(result.get("branch", "main")).strip_edges()
			if git_branch.is_empty():
				git_branch = "main"
			if not git_local.is_empty() and not git_remote.is_empty() and git_local != git_remote:
				var behind := _behind_count(str(result.get("counts", "")))
				if behind > 0:
					return _check_outcome(
						true,
						true,
						"update available. Local %s (%s), remote %s %s has %d new commit(s)." % [
							local_version, git_local, git_remote, git_branch, behind
						]
					)
				if behind == 0:
					return _check_outcome(
						true,
						false,
						"up to date (%s, %s; local commits ahead)." % [local_version, git_local]
					)
				return _check_outcome(
					true,
					true,
					"update available. Local %s (%s), remote %s %s." % [
						local_version, git_local, git_remote, git_branch
					]
				)
			if local_sha.is_empty():
				return _check_outcome(true, false, "up to date (%s)." % local_version)
			return _check_outcome(true, false, "up to date (%s, %s)." % [local_version, local_sha])
		return _check_outcome(
			true,
			true,
			"update available. Local %s, latest %s." % [local_version, remote_version]
		)
	if mode == "git":
		var branch := str(result.get("branch", "main"))
		var result_local_sha := str(result.get("local_sha", ""))
		var remote_sha := str(result.get("remote_sha", ""))
		var counts := str(result.get("counts", ""))
		if result_local_sha.is_empty() or remote_sha.is_empty():
			return _check_outcome(false, false, "could not determine local/remote version.")
		if result_local_sha == remote_sha:
			return _check_outcome(true, false, "up to date (%s on %s)." % [result_local_sha, branch])
		return _check_outcome(
			true,
			true,
			"update available. Local %s, remote %s (%s)." % [result_local_sha, remote_sha, counts]
		)
	return _check_outcome(false, false, "could not check online (version check unavailable).")


static func _check_outcome(ok: bool, available: bool, detail: String) -> Dictionary:
	return {
		"ok": ok,
		"available": available,
		"status": "Update status: %s" % detail,
		"button_text": DEFAULT_UPDATE_BUTTON,
	}


static func build_relaunch_plan(
	root: String,
	is_windows: bool,
	launcher_exists: bool,
	exe_path: String,
	cmdline_args: PackedStringArray
) -> Dictionary:
	if is_windows and launcher_exists:
		var launcher := windows_path(root.path_join("Play Janus.cmd"))
		return {
			"kind": "launcher",
			"target": launcher,
			"args": PackedStringArray(),
			"fallback_target": "cmd.exe",
			"fallback_args": PackedStringArray(["/c", "start", "", launcher]),
		}
	var target := windows_path(exe_path) if is_windows else exe_path
	return {
		"kind": "executable",
		"target": target,
		"args": cmdline_args.duplicate(),
		"fallback_target": target,
		"fallback_args": cmdline_args.duplicate(),
	}
