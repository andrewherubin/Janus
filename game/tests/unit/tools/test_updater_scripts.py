"""Regression checks for the hidden-window updater, release flow, and installer."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path
from typing import List, Optional

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_release as release  # noqa: E402


def _read(name: str) -> str:
    return (REPO_ROOT / name).read_text(encoding="utf-8")


def _powershell() -> Optional[str]:
    return shutil.which("powershell") or shutil.which("pwsh")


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


def test_update_script_supports_verified_release_rollback_and_safe_fallback():
    script = _read("update.ps1")
    assert "[switch]$Force" in script
    assert "[switch]$SkipPostSteps" in script
    assert "[switch]$CheckOnly" in script
    assert "[string]$StatusFile" in script
    assert "[string]$RunId" in script
    assert "[string]$ProjectRoot" in script
    assert "[string]$ReleaseBaseUrl" in script
    assert "[string]$MainArchiveUrl" in script
    assert "[string]$RemoteVersionUrl" in script
    assert "https://api.github.com/repos/andrewherubin/Janus/releases/latest" in script
    assert "ConvertFrom-ReleaseMetadata" in script
    assert '"tag_name"' in script
    assert "run_id = $RunId" in script
    assert "trap {" in script
    assert 'Write-Status "error" $message "error"' in script
    assert 'Write-Status "done"' in script
    assert "Move-Item -LiteralPath $tempPath" in script
    assert "function Invoke-Process" in script
    assert "CreateNoWindow = $true" in script
    assert "WaitForExit($TimeoutMs)" in script
    assert "[int]$TimeoutSec = 8" in script
    assert "$http.Timeout = $TimeoutSec * 1000" in script
    assert "request.Timeout = 30000" in script
    assert "ReadWriteTimeout = 30000" in script
    assert "if ($CheckOnly) {" in script
    assert "function Try-Get-ReleaseUpdate" in script
    assert "function Apply-VerifiedReleasePackage" in script
    assert "function Read-ChecksumsFile" in script
    assert "function Get-Sha256Hex" in script
    assert "Release package checksum mismatch" in script
    assert "Release manifest checksum mismatch" in script
    assert "janus-release-manifest" in script
    assert "function Start-UpdateBackup" in script
    assert "function Restore-UpdateBackup" in script
    assert "Update failed; previous files were restored" in script
    assert "function Apply-FallbackMainArchive" in script
    assert "function Download-And-OverlayZip" not in script
    assert "git" in script and "pull" in script and "--ff-only" in script
    assert "origin/main" in script
    assert "reset --hard" not in script.lower()
    assert "Local changes detected" in script
    assert "without resetting git" in script
    assert "SkipPostSteps" in script
    assert "Expand-Archive" in script
    assert "Copy-Tree" in script
    assert "--headless" in script
    assert "--import" in script
    assert "--quit" in script
    assert "function Update-DesktopShortcutIcon" in script
    assert "function Get-ShortcutIconPath" in script
    assert "function Get-Sha256Hex" in script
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
    assert 'Write-Status "done" "Update complete. Restarting..." "done" @{ progress = 100; source = $updateSource }' in script


def test_installer_consumes_verified_release_artifacts_with_backup_rollback():
    installer = _read("tools/installer/Installer.cs")
    assert "ReleaseBaseUrl" in installer
    assert "LatestReleaseUrl" in installer
    assert "https://api.github.com/repos/andrewherubin/Janus/releases/latest" in installer
    assert "ParseReleaseVersion" in installer
    assert "tag_name" in installer
    assert "SHA256SUMS.txt" in installer
    assert "janus-release-manifest" in installer
    assert "VerifyReleaseArtifacts" in installer
    assert "ComputeSha256" in installer
    assert "checksum mismatch" in installer
    assert "TryInstallFromRelease" in installer
    assert "DownloadAndExtractFallback" in installer
    assert "MainArchiveUrl" in installer
    assert "ApplyDirectoryWithBackup" in installer
    assert "previous files were restored" in installer
    assert "ZipFile.ExtractToDirectory" in installer
    assert "ShouldSkipRelative" in installer
    assert 'string launchVbs = Path.Combine(target, "launch.vbs");' in installer
    assert 'string wscriptPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "wscript.exe");' in installer
    assert "bool hiddenReady = File.Exists(launchVbs) && File.Exists(wscriptPath);" in installer
    assert "$s.Arguments='//B //Nologo ' + [char]34 + '" in installer
    assert 'wscript.exe //B //Nologo \\"%~dp0launch.vbs\\" %*' in installer


def test_update_cmd_still_delegates_to_update_ps1():
    cmd = _read("update.cmd")
    assert 'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" %*' in cmd
    assert "pause" in cmd


@pytest.mark.skipif(_powershell() is None, reason="PowerShell is not installed")
def test_powershell_scripts_parse_without_syntax_errors(tmp_path):
    shell = _powershell()
    for name in ("update.ps1", "launch.ps1", "install.ps1"):
        path = (REPO_ROOT / name).resolve()
        script = (
            "$errors = $null; "
            "[void][System.Management.Automation.Language.Parser]::ParseFile("
            f"'{str(path).replace(chr(39), chr(39) * 2)}', [ref]$null, [ref]$errors); "
            "if ($errors -and $errors.Count -gt 0) { "
            "$errors | ForEach-Object { Write-Output $_.Message }; exit 1 }"
        )
        result = subprocess.run(
            [shell, "-NoProfile", "-NonInteractive", "-Command", script],
            capture_output=True,
            text=True,
            timeout=60,
        )
        assert result.returncode == 0, f"{name} syntax errors: {result.stdout}{result.stderr}"


def _write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def _write_release_metadata(directory: Path, version: str) -> Path:
    metadata = directory / "release.json"
    _write(metadata, json.dumps({"tag_name": f"v{version}"}) + "\n")
    return metadata


def _make_source_repo(tmp_path: Path, version: str = "1.2.3") -> Path:
    repo = tmp_path / "source"
    _write(repo / "project.godot", "config_version=5\n")
    _write(repo / "LICENSE", "MIT\n")
    _write(repo / "README.md", "# Janus fixture\n")
    _write(repo / "tools/example.py", "print('ok')\n")
    return repo


def _prepare_release_files(tmp_path: Path, version: str = "1.2.3") -> Path:
    source_repo = _make_source_repo(tmp_path, version)
    build_out = tmp_path / "release-out"
    release.build_release(source_repo, build_out, version_override=version)
    release_base = tmp_path / "releases" / "download"
    version_dir = release_base / f"v{version}"
    version_dir.mkdir(parents=True, exist_ok=True)
    for item in build_out.iterdir():
        shutil.copy2(item, version_dir / item.name)
    _write_release_metadata(tmp_path / "remote", version)
    return release_base


def _make_install(tmp_path: Path, name: str) -> Path:
    target = tmp_path / name
    _write(target / "VERSION", "0.0.1\n")
    _write(target / "project.godot", "config_version=5\n# old\n")
    _write(target / "README.md", "old docs\n")
    _write(target / "game/src/ui/old.txt", "keep local file\n")
    return target


def _run_update(tmp_path: Path, target: Path, release_base: Path, status_name: str = "status.json"):
    shell = _powershell()
    status_path = tmp_path / status_name
    cmd = [
        shell,
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        str(REPO_ROOT / "update.ps1"),
        "-ProjectRoot",
        str(target),
        "-StatusFile",
        str(status_path),
        "-RunId",
        "fixture-run",
        "-SkipPostSteps",
        "-ReleaseBaseUrl",
        str(release_base),
        "-RemoteVersionUrl",
        str(tmp_path / "remote" / "release.json"),
        "-MainArchiveUrl",
        str(tmp_path / "fallback-main.zip"),
    ]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    status = json.loads(status_path.read_text(encoding="utf-8")) if status_path.is_file() else {}
    return result, status


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_applies_verified_release_preserving_local_files(tmp_path):
    release_base = _prepare_release_files(tmp_path)
    target = _make_install(tmp_path, "install")

    result, status = _run_update(tmp_path, target, release_base)

    assert result.returncode == 0, result.stdout + result.stderr
    assert status.get("state") == "done"
    assert "release:1.2.3" in str(status.get("source", ""))
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "1.2.3"
    assert (target / "README.md").read_text(encoding="utf-8") == "# Janus fixture\n"
    assert (target / "tools/example.py").is_file()
    assert (target / "game/src/ui/old.txt").read_text(encoding="utf-8") == "keep local file\n"


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_rejects_tampered_release_without_touching_install(tmp_path):
    release_base = _prepare_release_files(tmp_path)
    target = _make_install(tmp_path, "install-tamper")
    zip_path = release_base / "v1.2.3" / "Janus-1.2.3.zip"
    zip_path.write_bytes(zip_path.read_bytes() + b"tamper")

    result, status = _run_update(tmp_path, target, release_base)

    assert result.returncode != 0
    assert status.get("state") == "error"
    assert "checksum" in str(status.get("message", "")).lower()
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "0.0.1"
    assert (target / "README.md").read_text(encoding="utf-8") == "old docs\n"


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_rolls_back_when_apply_fails(tmp_path):
    release_base = _prepare_release_files(tmp_path)
    target = _make_install(tmp_path, "install-rollback")
    # Release package has LICENSE (does not exist in target) before README.md.
    # A directory at README.md makes apply fail after LICENSE is copied, which
    # must be rolled back (removed) and existing files left intact.
    (target / "README.md").unlink()
    (target / "README.md").mkdir()

    result, status = _run_update(tmp_path, target, release_base)

    assert result.returncode != 0
    assert status.get("state") == "error"
    assert "restored" in str(status.get("message", "")).lower()
    assert not (target / "LICENSE").exists()
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "0.0.1"
    assert (target / "README.md").is_dir()


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_main_archive_fallback_is_non_destructive(tmp_path):
    # No release artifacts exist; fallback archive is a local fixture zip.
    _write_release_metadata(tmp_path / "remote", "1.2.3")
    source = _make_source_repo(tmp_path, "1.2.3")
    archive = tmp_path / "fallback-main.zip"
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for path in sorted(source.rglob("*")):
            if path.is_file():
                arcname = "Janus-main/" + path.relative_to(source).as_posix()
                zf.writestr(arcname, path.read_bytes())
    target = _make_install(tmp_path, "install-fallback")

    result, status = _run_update(tmp_path, target, tmp_path / "missing-releases")

    assert result.returncode == 0, result.stdout + result.stderr
    assert status.get("state") == "done"
    assert "main_archive_fallback" in str(status.get("source", ""))
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "1.2.3"
    assert (target / "game/src/ui/old.txt").read_text(encoding="utf-8") == "keep local file\n"


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_ignores_runtime_artifacts_in_dirty_git_install(tmp_path):
    """In-game update must not be blocked by local updater/Godot runtime artifacts."""
    _write_release_metadata(tmp_path / "remote", "1.2.3")
    source = _make_source_repo(tmp_path, "1.2.3")
    archive = tmp_path / "fallback-main.zip"
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for path in sorted(source.rglob("*")):
            if path.is_file():
                arcname = "Janus-main/" + path.relative_to(source).as_posix()
                zf.writestr(arcname, path.read_bytes())

    target = _make_install(tmp_path, "install-git-dirty")
    subprocess.run(["git", "init"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "config", "user.name", "Test"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "add", "-A"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "commit", "-m", "init"], cwd=target, check=True, capture_output=True, text=True)

    # Simulate artifacts created by a real installed copy.
    _write(target / "tools/godot/4.8/Godot_v4.8-stable_win64.exe", "binary-placeholder\n")
    _write(target / "update-status.json", '{"state":"done"}\n')
    _write(target / "Play Janus.cmd", "@echo off\r\n")

    result, status = _run_update(tmp_path, target, tmp_path / "missing-releases")

    assert result.returncode == 0, result.stdout + result.stderr
    assert status.get("state") == "done"
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "1.2.3"
    assert (target / "game/src/ui/old.txt").read_text(encoding="utf-8") == "keep local file\n"


@pytest.mark.skipif(
    _powershell() is None or sys.platform != "win32",
    reason="update.ps1 fixture smoke requires Windows PowerShell",
)
def test_update_script_still_blocks_real_source_edits_in_git_install(tmp_path):
    release_base = _prepare_release_files(tmp_path)
    target = _make_install(tmp_path, "install-git-real-edit")
    subprocess.run(["git", "init"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "config", "user.name", "Test"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "add", "-A"], cwd=target, check=True, capture_output=True, text=True)
    subprocess.run(["git", "commit", "-m", "init"], cwd=target, check=True, capture_output=True, text=True)

    # A real user source edit must still block update.
    _write(target / "game/src/ui/old.txt", "my local edit\n")

    result, status = _run_update(tmp_path, target, release_base)

    assert result.returncode != 0
    assert status.get("state") == "error"
    assert "local changes detected" in str(status.get("message", "")).lower()
    assert (target / "VERSION").read_text(encoding="utf-8").strip() == "0.0.1"
    assert (target / "game/src/ui/old.txt").read_text(encoding="utf-8") == "my local edit\n"
