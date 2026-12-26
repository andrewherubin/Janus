"""Regression checks for the windowless detached Windows game launcher."""

from __future__ import annotations

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]


def _read(name: str) -> str:
    return (REPO_ROOT / name).read_text(encoding="utf-8")


def test_launch_vbs_is_ascii_windowless_and_detached():
    path = REPO_ROOT / "launch.vbs"
    assert path.is_file()
    raw = path.read_bytes()
    assert raw.isascii(), "launch.vbs should stay ASCII so WSH parses it on any locale"
    vbs = raw.decode("ascii")
    assert "Option Explicit" in vbs
    assert "Function QuoteArg" in vbs
    assert 'CreateObject("WScript.Shell")' in vbs
    assert "powershell.exe" in vbs
    assert " -WindowStyle Hidden " in vbs
    assert " -Detach" in vbs
    assert 'scriptPath = fso.BuildPath(root, "launch.ps1")' in vbs
    assert "shell.Run command, 0, False" in vbs
    assert "WScript.Echo" not in vbs
    assert "WScript.Sleep" not in vbs
    assert "WScript.Quit 0" in vbs


def test_launch_ps1_detaches_godot_and_releases_powershell():
    script = _read("launch.ps1")
    assert "[switch]$Detach" in script
    assert "Start-Process -FilePath $godot" in script
    assert "-ArgumentList $argString" in script
    assert "-WorkingDirectory $godotProject" in script
    assert "-WindowStyle Normal" in script
    assert "if ($Detach)" in script
    assert "System.Windows.Forms.MessageBox" in script
    assert "Wait-Process" not in script
    assert "WaitForExit" not in script
    detach_idx = script.index("if ($Detach)")
    start_idx = script.index("Start-Process -FilePath $godot", detach_idx)
    exit_idx = script.index("exit 0", start_idx)
    assert detach_idx < start_idx < exit_idx


def test_cmd_launchers_hand_off_to_windowless_vbs_without_powershell():
    launch_cmd = _read("launch.cmd")
    assert 'wscript.exe //B //Nologo "%~dp0launch.vbs" %*' in launch_cmd
    assert "powershell" not in launch_cmd.lower()
    assert "pause" not in launch_cmd.lower()

    play_cmd = _read("Play-Janus.cmd")
    assert 'call "%~dp0launch.cmd" %*' in play_cmd
    assert "powershell" not in play_cmd.lower()


def test_shortcuts_target_windowless_wscript_launcher():
    install_script = _read("install.ps1")
    assert "$launchVbs = Join-Path $repoRoot \"launch.vbs\"" in install_script
    assert "$shortcut.TargetPath = $wscript" in install_script
    assert '$shortcut.Arguments = "//B //Nologo `"$launchVbs`""' in install_script
    assert "$shortcut.TargetPath = Join-Path $repoRoot \"launch.cmd\"" in install_script

    update_script = _read("update.ps1")
    assert "[switch]$RefreshShortcutOnly" in update_script
    assert "function Update-LauncherWrapper" in update_script
    assert "function Update-DesktopShortcutIcon" in update_script
    assert "$launchVbs = Join-Path $Root \"launch.vbs\"" in update_script
    assert "$shortcut.TargetPath = $wscript" in update_script
    assert '$shortcut.Arguments = "//B //Nologo `"$launchVbs`""' in update_script
    assert 'wscript.exe //B //Nologo `"%~dp0launch.vbs`"' in update_script
    assert "Update-LauncherWrapper $repoRoot" in update_script
    early = update_script.index("if ($RefreshShortcutOnly)")
    wrapper = update_script.index("Update-LauncherWrapper $repoRoot", early)
    shortcut = update_script.index("Update-DesktopShortcutIcon $repoRoot", early)
    assert early < wrapper < shortcut

    installer = _read("tools/installer/Installer.cs")
    assert 'string launchVbs = Path.Combine(target, "launch.vbs");' in installer
    assert 'string wscriptPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "wscript.exe");' in installer
    assert "bool hiddenReady = File.Exists(launchVbs) && File.Exists(wscriptPath);" in installer
    assert "$s.Arguments='//B //Nologo ' + [char]34 + '" in installer
    assert 'wscript.exe //B //Nologo \\"%~dp0launch.vbs\\" %*' in installer
    assert "static string CreateLauncher(string target)" in installer


def test_boot_self_heals_legacy_launcher_once_per_version():
    boot = _read("game/src/ui/boot.gd")
    helper = _read("game/src/ui/updater_launcher.gd")
    assert "_refresh_legacy_launcher_once()" in boot
    assert "launcher_needs_shortcut_refresh" in helper
    assert "build_powershell_refresh_args" in helper
    assert "launcher-refresh.txt" in boot
    assert 'wrapper_path := root.path_join("Play Janus.cmd")' in boot
    assert 'ps1 := root.path_join("update.ps1")' in boot
