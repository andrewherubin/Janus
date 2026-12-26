"""Regression checks for the hidden-window updater launcher and boot wiring."""

from __future__ import annotations

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]


def _read(name: str) -> str:
    return (REPO_ROOT / name).read_text(encoding="utf-8")


def test_hidden_launcher_uses_wscript_shell_run_with_hidden_window():
    vbs_path = REPO_ROOT / "launch-hidden.vbs"
    assert vbs_path.is_file()
    raw = vbs_path.read_bytes()
    assert raw.isascii(), "VBS launcher should stay ASCII so WSH parses it on any locale"
    vbs = raw.decode("ascii")
    assert "Option Explicit" in vbs
    assert "Function QuoteArg" in vbs
    assert 'CreateObject("WScript.Shell")' in vbs
    assert "shell.Run command, 0, False" in vbs
    assert "WScript.Echo" not in vbs
    assert "WScript.Sleep" not in vbs
    assert "WScript.Quit 2" in vbs


def test_boot_uses_hidden_launcher_and_async_status_files():
    boot = _read("game/src/ui/boot.gd")
    helper = _read("game/src/ui/updater_launcher.gd")
    assert 'preload("res://game/src/ui/updater_launcher.gd")' in boot
    assert "HIDDEN_LAUNCHER_FILE" in boot
    assert 'OS.create_process("wscript.exe"' in boot
    assert 'OS.create_process("powershell.exe"' not in boot
    assert 'OS.execute("powershell.exe"' not in boot
    assert "_launch_hidden" in boot
    assert "parse_status_text" in boot
    assert "format_check_outcome" in boot
    assert "build_powershell_update_args" in boot
    assert "build_relaunch_plan" in boot
    assert "update-check.json" in boot
    assert "update-status.json" in boot
    assert "UPDATE_START_TIMEOUT_MS" in boot
    assert "UPDATE_STALL_TIMEOUT_MS" in boot
    assert "CHECK_TIMEOUT_MS" in boot
    assert "Play Janus.cmd" in boot
    assert "HIDDEN_LAUNCHER_FILE" in helper
    assert "launch-hidden.vbs" in helper or "HIDDEN_LAUNCHER_FILE" in helper
    assert '"//B"' in helper
    assert '"//Nologo"' in helper
    assert '"-CheckOnly"' in helper
    assert '"-WindowStyle"' in helper
    assert '"Hidden"' in helper


def test_update_script_supports_check_only_run_ids_and_terminal_errors():
    script = _read("update.ps1")
    assert "[switch]$CheckOnly" in script
    assert "[string]$StatusFile" in script
    assert "[string]$RunId" in script
    assert "[string]$ProjectRoot" in script
    assert "run_id = $RunId" in script
    assert "trap {" in script
    assert "Write-Status \"error\" $message \"error\"" in script
    assert "Write-Status \"done\"" in script
    assert "Move-Item -LiteralPath $tempPath" in script
    assert "function Invoke-Process" in script
    assert "CreateNoWindow = $true" in script
    assert "WaitForExit($TimeoutMs)" in script
    assert "TimeoutSec 8" in script
    assert "request.Timeout = 30000" in script
    assert "ReadWriteTimeout = 30000" in script
    assert "if ($CheckOnly) {" in script
    assert "function Download-And-OverlayZip" in script
    assert "git" in script and "pull" in script and "reset" in script
    assert "origin/main" in script
    assert "Expand-Archive" in script
    assert "Copy-Tree" in script
    assert "--headless" in script
    assert "--import" in script
    assert "--quit" in script
    assert "function Update-DesktopShortcutIcon" in script
    assert "function Get-ShortcutIconPath" in script
    assert "Get-FileHash" in script
    assert "Copy-Item -LiteralPath $iconPath -Destination $cachedIcon -Force" in script
    assert "Invoke-ShellIconRefresh" in script
    assert "SHChangeNotify" in script
    assert "IconLocation" in script
    assert "GIT_TERMINAL_PROMPT" in script
    assert "function Get-GitCheckInfo" in script
    assert "git_checked" in script
    assert "remote_sha" in script
    assert "HEAD...origin/main" in script
    assert "function Download-FileWithProgress" in script
    assert "progress = $pct" in script
    assert "Write-Status \"done\" \"Update complete. Restarting...\" \"done\" @{ progress = 100 }" in script


def test_update_cmd_still_delegates_to_update_ps1():
    cmd = _read("update.cmd")
    assert 'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" %*' in cmd
    assert "pause" in cmd
