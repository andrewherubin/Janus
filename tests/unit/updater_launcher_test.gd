extends "res://tests/framework/test_case.gd"

## Pure updater launcher/status helper tests (no processes or network).

const UpdaterLauncherScript = preload("res://game/src/ui/updater_launcher.gd")


func test_windows_path_normalizes_separators_and_trailing_slashes() -> void:
	assert_eq(UpdaterLauncherScript.windows_path("C:/Users/Jane/Janus/"), "C:\\Users\\Jane\\Janus")
	assert_eq(UpdaterLauncherScript.windows_path("C:\\Users\\Jane\\Janus\\"), "C:\\Users\\Jane\\Janus")
	assert_eq(UpdaterLauncherScript.windows_path("C:/"), "C:\\")
	assert_eq(UpdaterLauncherScript.windows_path("plain"), "plain")


func test_hidden_launcher_args_preserve_spaced_unicode_arguments() -> void:
	var target_args := PackedStringArray([
		"-NoProfile",
		"-File",
		"C:\\Program Files\\Janus ünïcode\\update.ps1",
		"value with spaces",
	])
	var args := UpdaterLauncherScript.build_hidden_launch_args(
		"C:/Program Files/Janus/launch-hidden.vbs",
		"powershell.exe",
		target_args
	)
	assert_eq(args.size(), 8)
	assert_eq(args[0], "//B")
	assert_eq(args[1], "//Nologo")
	assert_eq(args[2], "C:\\Program Files\\Janus\\launch-hidden.vbs")
	assert_eq(args[3], "powershell.exe")
	assert_eq(args[4], "-NoProfile")
	assert_eq(args[5], "-File")
	assert_eq(args[6], "C:\\Program Files\\Janus ünïcode\\update.ps1")
	assert_eq(args[7], "value with spaces")
	var launcher_args := UpdaterLauncherScript.build_hidden_launch_args(
		"C:/Janus/launch-hidden.vbs",
		"C:/Program Files/Janus/Play Janus.cmd",
		PackedStringArray()
	)
	assert_eq(launcher_args.size(), 4)
	assert_eq(launcher_args[3], "C:\\Program Files\\Janus\\Play Janus.cmd")


func test_powershell_update_args_use_hidden_noninteractive_flags() -> void:
	var args := UpdaterLauncherScript.build_powershell_update_args(
		"C:/Janus/update.ps1",
		"C:/Users/Test User/AppData/update-status.json",
		"C:/Janus/",
		"update-42",
		false
	)
	assert_true(args.has("-NoProfile"))
	assert_true(args.has("-NonInteractive"))
	assert_true(args.has("-WindowStyle"))
	assert_eq(args[args.find("-WindowStyle") + 1], "Hidden")
	assert_eq(args[args.find("-ExecutionPolicy") + 1], "Bypass")
	assert_eq(args[args.find("-File") + 1], "C:\\Janus\\update.ps1")
	assert_eq(args[args.find("-StatusFile") + 1], "C:\\Users\\Test User\\AppData\\update-status.json")
	assert_eq(args[args.find("-ProjectRoot") + 1], "C:\\Janus")
	assert_eq(args[args.find("-RunId") + 1], "update-42")
	assert_false(args.has("-CheckOnly"))

	var check_args := UpdaterLauncherScript.build_powershell_update_args(
		"C:/Janus/update.ps1",
		"C:/Users/Test User/AppData/update-check.json",
		"C:/Janus/",
		"check-7",
		true
	)
	assert_true(check_args.has("-CheckOnly"))
	assert_eq(check_args[check_args.find("-RunId") + 1], "check-7")


func test_powershell_refresh_args_and_legacy_launcher_detection() -> void:
	var args := UpdaterLauncherScript.build_powershell_refresh_args(
		"C:/Janus/update.ps1",
		"C:/Users/Jane/AppData/Local/Janus/game/"
	)
	assert_true(args.has("-WindowStyle"))
	assert_eq(args[args.find("-WindowStyle") + 1], "Hidden")
	assert_eq(args[args.find("-File") + 1], "C:\\Janus\\update.ps1")
	assert_eq(args[args.find("-ProjectRoot") + 1], "C:\\Users\\Jane\\AppData\\Local\\Janus\\game")
	assert_true(args.has("-RefreshShortcutOnly"))
	assert_true(UpdaterLauncherScript.launcher_needs_shortcut_refresh("@echo off\r\nset \"GODOT=C:\\Godot.exe\"\r\n\"%GODOT%\" --path \"%~dp0.\"\r\n"))
	assert_false(UpdaterLauncherScript.launcher_needs_shortcut_refresh("@echo off\r\nwscript.exe //B //Nologo \"%~dp0launch.vbs\" %*\r\n"))
	assert_false(UpdaterLauncherScript.launcher_needs_shortcut_refresh("@echo off\r\ncall \"%~dp0launch.cmd\" %*\r\n"))
	assert_false(UpdaterLauncherScript.launcher_needs_shortcut_refresh(""))


func test_parse_status_text_strips_bom_and_accepts_matching_run_id() -> void:
	var text := "\uFEFF{\"phase\":\"step\",\"state\":\"running\",\"message\":\"Downloading\",\"run_id\":\"run-1\"}"
	var parsed := UpdaterLauncherScript.parse_status_text(text, "run-1")
	assert_true(parsed["ok"])
	assert_eq(parsed["reason"], "")
	assert_eq(parsed["phase"], "step")
	assert_eq(parsed["state"], "running")
	assert_eq(parsed["message"], "Downloading")
	assert_eq(parsed["run_id"], "run-1")
	assert_eq(str(parsed["data"].get("message", "")), "Downloading")


func test_parse_status_text_rejects_stale_invalid_and_empty_payloads() -> void:
	var stale := UpdaterLauncherScript.parse_status_text(
		"{\"state\":\"done\",\"message\":\"old run\",\"run_id\":\"run-0\"}",
		"run-1"
	)
	assert_false(stale["ok"])
	assert_eq(stale["reason"], "stale")
	var invalid := UpdaterLauncherScript.parse_status_text("not json", "run-1")
	assert_false(invalid["ok"])
	assert_eq(invalid["reason"], "invalid")
	var empty := UpdaterLauncherScript.parse_status_text(" \n\t", "run-1")
	assert_false(empty["ok"])
	assert_eq(empty["reason"], "empty")


func test_format_check_outcome_version_mode() -> void:
	var up_to_date := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.2.3",
	})
	assert_true(up_to_date["ok"])
	assert_false(up_to_date["available"])
	assert_eq(up_to_date["status"], "Update status: up to date (1.2.3, abc1234).")
	assert_eq(up_to_date["button_text"], "Update & Restart")

	var no_sha := UpdaterLauncherScript.format_check_outcome("1.2.3", "", {
		"mode": "version",
		"remote_version": "1.2.3",
	})
	assert_eq(no_sha["status"], "Update status: up to date (1.2.3).")

	var available := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.3.0",
	})
	assert_true(available["ok"])
	assert_true(available["available"])
	assert_eq(available["status"], "Update status: update available. Local 1.2.3, latest 1.3.0.")


func test_format_check_outcome_detects_new_commits_when_version_matches() -> void:
	var behind := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.2.3",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "def5678",
		"counts": "0\t2",
	})
	assert_true(behind["ok"])
	assert_true(behind["available"])
	assert_eq(behind["status"], "Update status: update available. Local 1.2.3 (abc1234), remote def5678 main has 2 new commit(s).")

	var ahead := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.2.3",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "def5678",
		"counts": "2\t0",
	})
	assert_true(ahead["ok"])
	assert_false(ahead["available"])
	assert_eq(ahead["status"], "Update status: up to date (1.2.3, abc1234; local commits ahead).")

	var unknown_counts := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.2.3",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "def5678",
		"counts": "",
	})
	assert_true(unknown_counts["ok"])
	assert_true(unknown_counts["available"])
	assert_eq(unknown_counts["status"], "Update status: update available. Local 1.2.3 (abc1234), remote def5678 main.")

	var same_sha := UpdaterLauncherScript.format_check_outcome("1.2.3", "abc1234", {
		"mode": "version",
		"remote_version": "1.2.3",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "abc1234",
		"counts": "",
	})
	assert_true(same_sha["ok"])
	assert_false(same_sha["available"])
	assert_eq(same_sha["status"], "Update status: up to date (1.2.3, abc1234).")


func test_format_check_outcome_git_and_missing_modes() -> void:
	var git_same := UpdaterLauncherScript.format_check_outcome("dev", "abc", {
		"mode": "git",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "abc1234",
		"counts": "",
	})
	assert_true(git_same["ok"])
	assert_false(git_same["available"])
	assert_eq(git_same["status"], "Update status: up to date (abc1234 on main).")

	var git_ahead := UpdaterLauncherScript.format_check_outcome("dev", "abc", {
		"mode": "git",
		"branch": "main",
		"local_sha": "abc1234",
		"remote_sha": "def5678",
		"counts": "0\t2",
	})
	assert_true(git_ahead["available"])
	assert_eq(git_ahead["status"], "Update status: update available. Local abc1234, remote def5678 (0\t2).")

	var missing := UpdaterLauncherScript.format_check_outcome("dev", "abc", {"mode": "version", "remote_version": ""})
	assert_false(missing["ok"])
	assert_false(missing["available"])
	assert_eq(missing["status"], "Update status: could not check online (version check unavailable).")

	var unknown := UpdaterLauncherScript.format_check_outcome("dev", "abc", {"mode": "other"})
	assert_false(unknown["ok"])
	assert_false(unknown["available"])


func test_progress_percent_reads_clamps_and_falls_back() -> void:
	assert_eq(UpdaterLauncherScript.progress_percent({}, 0), 0)
	assert_eq(UpdaterLauncherScript.progress_percent({}, 42), 42)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": 37}, 0), 37)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": 150}, 0), 100)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": -5}, 20), 0)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": 12.8}, 0), 12)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": "bad"}, 33), 33)
	assert_eq(UpdaterLauncherScript.progress_percent({"progress": null}, 33), 33)


func test_relaunch_plan_prefers_installed_launcher_and_falls_back_to_exe() -> void:
	var launcher_plan := UpdaterLauncherScript.build_relaunch_plan(
		"C:/Users/Jane/AppData/Janus/game/",
		true,
		true,
		"C:/Godot/Godot_v4.8-stable_win64.exe",
		PackedStringArray(["--path", "C:/Users/Jane/AppData/Janus/game"])
	)
	assert_eq(launcher_plan["kind"], "launcher")
	assert_eq(launcher_plan["target"], "C:\\Users\\Jane\\AppData\\Janus\\game\\Play Janus.cmd")
	var launcher_args: PackedStringArray = launcher_plan["args"]
	assert_eq(launcher_args.size(), 0)
	assert_eq(launcher_plan["fallback_target"], "cmd.exe")
	var fallback_args: PackedStringArray = launcher_plan["fallback_args"]
	assert_eq(fallback_args[0], "/c")
	assert_eq(fallback_args[1], "start")
	assert_eq(fallback_args[2], "")
	assert_eq(fallback_args[3], "C:\\Users\\Jane\\AppData\\Janus\\game\\Play Janus.cmd")

	var dev_plan := UpdaterLauncherScript.build_relaunch_plan(
		"C:/Janus",
		true,
		false,
		"C:/Godot/Godot_v4.8-stable_win64_console.exe",
		PackedStringArray(["--path", "C:/Janus"])
	)
	assert_eq(dev_plan["kind"], "executable")
	assert_eq(dev_plan["target"], "C:\\Godot\\Godot_v4.8-stable_win64_console.exe")
	var dev_args: PackedStringArray = dev_plan["args"]
	assert_eq(dev_args.size(), 2)
	assert_eq(dev_args[1], "C:/Janus")

	var linux_plan := UpdaterLauncherScript.build_relaunch_plan(
		"/home/jane/Janus",
		false,
		true,
		"/usr/bin/godot",
		PackedStringArray(["--path", "/home/jane/Janus"])
	)
	assert_eq(linux_plan["kind"], "executable")
	assert_eq(linux_plan["target"], "/usr/bin/godot")
