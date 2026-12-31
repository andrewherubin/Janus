"""Tests for the local-only QA, save diagnostics, and release helper."""

from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import playtest_check as qa  # noqa: E402


def _write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def _valid_profile() -> dict:
    from platform_services.save import fresh_company_profile
    return fresh_company_profile(1916)


def test_save_inspection_reports_healthy_save_journal_and_backups(tmp_path):
    save_dir = tmp_path / "saves"
    _write(save_dir / "save.json", json.dumps(_valid_profile()))
    _write(save_dir / "journal.json", json.dumps([{"event": "extract"}]))
    _write(save_dir / "save.json.bak.20260101000000", json.dumps(_valid_profile()))
    _write(save_dir / "save.json.bak.20260102000000", "{broken")

    inspection = qa.inspect_save_dir(save_dir)

    assert inspection.exists is True
    assert inspection.save_valid is True
    assert inspection.journal_valid is True
    assert inspection.journal_entries == 1
    assert len(inspection.backups) == 2
    assert len(inspection.valid_backups) == 1
    assert len(inspection.invalid_backups) == 1
    assert inspection.newest_valid_backup == save_dir / "save.json.bak.20260101000000"
    assert qa.inspection_ok(inspection) is True
    report = qa.format_save_report(inspection)
    assert "Result: OK" in report
    assert "Newest valid backup" in report
    data = qa.inspection_to_dict(inspection)
    assert data["ok"] is True
    assert data["journal_entries"] == 1


def test_missing_save_directory_is_reported_as_issue(tmp_path):
    inspection = qa.inspect_save_dir(tmp_path / "missing")
    assert inspection.exists is False
    assert qa.inspection_ok(inspection) is False
    assert any("not found" in issue for issue in inspection.issues)


def test_recover_save_from_backup_preserves_corrupt_copy(tmp_path):
    save_dir = tmp_path / "saves"
    corrupt_text = "{not valid json"
    _write(save_dir / "save.json", corrupt_text)
    _write(save_dir / "save.json.bak.20260101000000", json.dumps(_valid_profile()))

    inspection = qa.inspect_save_dir(save_dir)
    assert inspection.save_valid is False
    assert qa.inspection_ok(inspection) is False

    result = qa.recover_save_from_backup(save_dir, stamp="recovery")
    assert result["recovered"] is True
    corrupt_copy = save_dir / "save.json.corrupt-recovery"
    assert corrupt_copy.read_text(encoding="utf-8") == corrupt_text
    assert json.loads((save_dir / "save.json").read_text(encoding="utf-8")) == _valid_profile()
    assert qa.inspection_ok(qa.inspect_save_dir(save_dir)) is True

    again = qa.recover_save_from_backup(save_dir)
    assert again["recovered"] is False
    assert "already valid" in again["message"]


def test_recover_without_valid_backup_leaves_files_untouched(tmp_path):
    save_dir = tmp_path / "saves"
    _write(save_dir / "save.json", "{bad")
    _write(save_dir / "save.json.bak.1", "{also bad")
    before = (save_dir / "save.json").read_bytes()

    result = qa.recover_save_from_backup(save_dir)

    assert result["recovered"] is False
    assert "no valid backup" in result["message"]
    assert (save_dir / "save.json").read_bytes() == before
    assert not list(save_dir.glob("save.json.corrupt-*"))


def test_export_save_backup_copies_save_journal_and_backups(tmp_path):
    save_dir = tmp_path / "saves"
    _write(save_dir / "save.json", json.dumps(_valid_profile()))
    _write(save_dir / "journal.json", "[]\n")
    _write(save_dir / "save.bak.20260101000000", json.dumps(_valid_profile()))
    out_dir = tmp_path / "diagnostics"

    destination = qa.export_save_backup(save_dir, out_dir, stamp="fixed")

    assert destination == out_dir
    assert sorted(path.name for path in destination.iterdir()) == [
        "journal.json",
        "save.bak.20260101000000",
        "save.json",
    ]
    with pytest.raises(qa.PlaytestCheckError, match="save directory not found"):
        qa.export_save_backup(tmp_path / "missing", out_dir)


def test_save_cli_reports_json_and_exit_codes(tmp_path, capsys):
    save_dir = tmp_path / "saves"
    _write(save_dir / "save.json", json.dumps(_valid_profile()))
    assert qa.main(["save", "--save-dir", str(save_dir), "--json"]) == 0
    output = capsys.readouterr().out
    assert '"ok": true' in output
    assert "journal_entries" in output

    corrupt_dir = tmp_path / "corrupt"
    _write(corrupt_dir / "save.json", "{bad")
    assert qa.main(["save", "--save-dir", str(corrupt_dir)]) == 1
    capsys.readouterr()
    assert qa.main(["save", "--save-dir", str(corrupt_dir), "--recover"]) == 1
    capsys.readouterr()
    assert qa.main(["save", "--save-dir", str(save_dir), "--backup-out", str(tmp_path / "backup")]) == 0
    assert "PASS save backup exported" in capsys.readouterr().out
    assert (tmp_path / "backup" / "save.json").is_file()


def test_default_save_paths_cover_platforms_and_override():
    home = Path.home()
    assert qa.godot_user_data_dir("win32", {"APPDATA": r"C:\Users\X\AppData\Roaming"}, Path(r"C:\Users\X")) == Path(
        r"C:\Users\X\AppData\Roaming"
    ) / "Godot" / "app_userdata" / "Janus"
    assert qa.godot_user_data_dir("win32", {}, Path(r"C:\Users\X")) == Path(r"C:\Users\X") / "AppData" / "Roaming" / "Godot" / "app_userdata" / "Janus"
    assert qa.godot_user_data_dir("linux", {"XDG_DATA_HOME": "/tmp/xdg"}, home) == Path("/tmp/xdg/godot/app_userdata/Janus")
    assert qa.godot_user_data_dir("linux", {}, home) == home / ".local" / "share" / "godot" / "app_userdata" / "Janus"
    assert qa.godot_user_data_dir("darwin", {}, home) == home / "Library" / "Application Support" / "Godot" / "app_userdata" / "Janus"
    assert qa.python_save_dir({"JANUS_SAVE_DIR": "/custom/save"}, home) == Path("/custom/save")
    assert qa.python_save_dir({}, home) == home / ".janus"


def test_run_checks_uses_injected_executor_and_skips_missing_godot(monkeypatch):
    monkeypatch.delenv("GODOT_BIN", raising=False)
    monkeypatch.setattr(qa.shutil, "which", lambda name: None)
    seen: list[tuple[str, ...]] = []

    def execute(cmd, root):
        seen.append(tuple(str(part) for part in cmd))
        return 0, "ok", ""

    results = qa.run_checks(
        REPO_ROOT,
        skip_coverage=True,
        execute=execute,
        print_fn=lambda message: None,
    )
    names = [result.name for result in results]
    assert names[:4] == ["verify", "python tests", "multiplayer harness", "release build"]
    assert "release verify" in names
    assert all(name not in names for name in ("coverage >=95%",))
    assert names.count("godot tests") == 1
    assert all(result.status == "SKIP" for result in results if result.name.startswith("net smoke") or result.name == "godot tests")
    assert any("tools/dev.py" in " ".join(cmd) and "verify" in cmd for cmd in seen)
    assert any("--verify" in cmd for cmd in seen)
    summary = qa.format_results(results)
    assert "0 failed" in summary
    assert "SKIP" in summary


def test_run_checks_default_coverage_gate_replaces_duplicate_plain_pytest():
    seen: list[tuple[str, ...]] = []

    def execute(cmd, root):
        seen.append(tuple(str(part) for part in cmd))
        return 0, "ok", ""

    results = qa.run_checks(
        REPO_ROOT,
        skip_godot=True,
        execute=execute,
        print_fn=lambda message: None,
    )
    names = [result.name for result in results]
    assert names[:3] == ["verify", "coverage >=95%", "multiplayer harness"]
    assert "python tests" not in names
    coverage_cmds = [cmd for cmd in seen if "tools/dev.py" in " ".join(cmd) and "coverage" in cmd]
    assert len(coverage_cmds) == 1
    assert not any("dev.py" in " ".join(cmd) and cmd[-1] == "test" for cmd in seen)


def test_run_checks_builds_release_with_local_version_when_no_version_or_tags(tmp_path):
    repo = tmp_path / "repo"
    _write(repo / "project.godot", "config_version=5\n")
    seen: list[tuple[str, ...]] = []

    def execute(cmd, root):
        seen.append(tuple(str(part) for part in cmd))
        return 0, "ok", ""

    results = qa.run_checks(
        repo,
        skip_godot=True,
        skip_coverage=True,
        execute=execute,
        print_fn=lambda message: None,
    )
    assert "release build" in [result.name for result in results]
    release_cmds = [cmd for cmd in seen if "tools/build_release.py" in " ".join(cmd)]
    assert release_cmds
    for cmd in release_cmds:
        assert "--version" in cmd
        assert "0.0.0-local" in cmd


def test_run_checks_runs_godot_gates_when_binary_provided():
    seen: list[tuple[str, ...]] = []

    def execute(cmd, root):
        seen.append(tuple(str(part) for part in cmd))
        return 0, "ok", ""

    results = qa.run_checks(
        REPO_ROOT,
        godot_bin="C:/fake/godot.exe",
        skip_coverage=True,
        execute=execute,
        print_fn=lambda message: None,
    )
    godot_results = [result for result in results if "godot" in result.name or "net smoke" in result.name]
    assert [result.name for result in godot_results] == ["godot tests", "net smoke lobby", "net smoke mission"]
    assert all(result.status == "PASS" for result in godot_results)
    assert any("--mode" in cmd and "mission" in cmd for cmd in seen)


def test_run_checks_requires_godot_when_requested(monkeypatch):
    monkeypatch.delenv("GODOT_BIN", raising=False)
    monkeypatch.setattr(qa.shutil, "which", lambda name: None)
    results = qa.run_checks(
        REPO_ROOT,
        skip_coverage=True,
        require_godot=True,
        execute=lambda cmd, root: (0, "ok", ""),
        print_fn=lambda message: None,
    )
    failed = [result for result in results if result.status == "FAIL"]
    assert {result.name for result in failed} == {"godot tests", "net smoke lobby", "net smoke mission"}


def test_run_gate_reports_failure_tail():
    messages: list[str] = []
    result = qa.run_gate(
        "sample gate",
        ["cmd"],
        REPO_ROOT,
        execute=lambda cmd, root: (1, "\n".join(f"line {i}" for i in range(40)), "stderr detail"),
        print_fn=messages.append,
    )
    assert result.status == "FAIL"
    assert "FAIL sample gate" in messages[0]
    assert "stderr detail" in messages[1]
    assert "line 0" not in messages[1]
    assert "line 39" in messages[1]


def test_checklist_command_lists_local_paths_and_manual_items(capsys):
    assert qa.main(["checklist"]) == 0
    output = capsys.readouterr().out
    assert "docs/PLAYTEST.md" in output
    assert "docs/context/NET_SMOKE.md" in output
    assert "no telemetry" in output.lower()
    assert "godot" in output.lower()
    assert "Listening QA" in output


def test_release_command_builds_verifies_and_detects_tampering(tmp_path, capsys):
    repo = tmp_path / "repo"
    _write(repo / "VERSION", "1.2.3\n")
    _write(repo / "project.godot", "config_version=5\n")
    _write(repo / "README.md", "# Janus\n")
    out_dir = tmp_path / "out"

    assert qa.main(["release", "--repo-root", str(repo), "--out-dir", str(out_dir)]) == 0
    assert "PASS release build+verify" in capsys.readouterr().out
    assert (out_dir / "Janus-1.2.3.zip").is_file()
    assert qa.main(["release", "--repo-root", str(repo), "--out-dir", str(out_dir), "--verify"]) == 0
    assert "PASS release verification" in capsys.readouterr().out

    (out_dir / "SHA256SUMS.txt").write_bytes(b"bad\n")
    assert qa.main(["release", "--repo-root", str(repo), "--out-dir", str(out_dir), "--verify"]) == 1
    assert "FAIL release" in capsys.readouterr().out


def test_release_command_accepts_explicit_version_without_repo_version(tmp_path, capsys):
    repo = tmp_path / "repo"
    _write(repo / "project.godot", "config_version=5\n")
    _write(repo / "README.md", "# Janus\n")
    out_dir = tmp_path / "out"

    assert (
        qa.main(
            [
                "release",
                "--repo-root",
                str(repo),
                "--out-dir",
                str(out_dir),
                "--version",
                "2.0.0-rc.1",
            ]
        )
        == 0
    )
    output = capsys.readouterr().out
    assert "PASS release build+verify version=2.0.0-rc.1" in output
    assert (out_dir / "Janus-2.0.0-rc.1.zip").is_file()
    assert (
        qa.main(
            [
                "release",
                "--repo-root",
                str(repo),
                "--out-dir",
                str(out_dir),
                "--verify",
                "--version",
                "2.0.0-rc.1",
            ]
        )
        == 0
    )
    assert "PASS release verification version=2.0.0-rc.1" in capsys.readouterr().out
    assert qa.main(["release", "--repo-root", str(repo), "--out-dir", str(out_dir), "--verify"]) == 1
    assert "FAIL release" in capsys.readouterr().out


def test_cli_without_command_prints_help_and_returns_two(capsys):
    assert qa.main([]) == 2
    assert "usage:" in capsys.readouterr().out
