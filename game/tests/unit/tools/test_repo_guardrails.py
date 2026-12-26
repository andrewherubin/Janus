"""Tests for repo guardrails (tools/check_architecture.py, validate_content.py)."""

from __future__ import annotations

import configparser
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import check_architecture as arch  # noqa: E402
import validate_content  # noqa: E402


def _make_repo(tmp_path: Path) -> Path:
    for required in arch.REQUIRED_CONTEXT_FILES:
        target = tmp_path / required
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("# required\n", encoding="utf-8")
    for required in arch.REQUIRED_CONFIG_FILES:
        target = tmp_path / required
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("[run]\n", encoding="utf-8")
    (tmp_path / "game" / "src" / "core").mkdir(parents=True)
    (tmp_path / "game" / "data").mkdir(parents=True)
    return tmp_path


def test_coverage_gate_configuration_is_enforced():
    config = configparser.ConfigParser()
    config.read(REPO_ROOT / ".coveragerc", encoding="utf-8")
    assert config["run"]["branch"] == "True"
    assert "game/src" in config["run"]["source"]
    assert config["report"]["fail_under"].isdigit()
    assert int(config["report"]["fail_under"]) >= 95
    requirements = (REPO_ROOT / "tools" / "requirements.txt").read_text(encoding="utf-8")
    assert "coverage==" in requirements


def test_current_repo_passes_guardrails():
    assert arch.check_tree(REPO_ROOT) == []


def test_current_content_validates(capsys):
    assert validate_content.main() == 0
    assert "PASS content validation" in capsys.readouterr().out


def test_markdown_disguised_as_gd_is_rejected(tmp_path):
    repo = _make_repo(tmp_path)
    fake = repo / "game" / "src" / "fake_screen.gd"
    fake.write_text("# Screen\n\n" + "**Status" + ":** Implemented\n", encoding="utf-8")
    errors = arch.check_tree(repo)
    assert any("fake_screen.gd" in e and "Markdown artifact" in e for e in errors)


def test_placeholder_production_function_is_rejected(tmp_path):
    repo = _make_repo(tmp_path)
    stub = repo / "game" / "src" / "core" / "stub.py"
    stub.write_text('def do_work():\n    """Never implemented."""\n    pass\n', encoding="utf-8")
    errors = arch.check_tree(repo)
    assert any("placeholder function 'do_work'" in e for e in errors)


def test_core_cannot_import_app_or_third_party(tmp_path):
    repo = _make_repo(tmp_path)
    bad = repo / "game" / "src" / "core" / "bad.py"
    bad.write_text(
        "from app.main import AppFlow\nimport godot\n",
        encoding="utf-8",
    )
    errors = arch.check_tree(repo)
    assert any("may not import internal package 'app'" in e for e in errors)
    assert any("may only import stdlib" in e for e in errors)


def test_package_shadowing_stdlib_is_rejected(tmp_path):
    repo = _make_repo(tmp_path)
    (repo / "game" / "src" / "platform").mkdir()
    errors = arch.check_tree(repo)
    assert any("shadows Python stdlib" in e for e in errors)


def test_invalid_content_json_is_rejected(tmp_path):
    repo = _make_repo(tmp_path)
    for name in ("eras.json", "weapons.json", "enemies.json"):
        (repo / "game" / "data" / name).write_text("{}", encoding="utf-8")
    (repo / "game" / "data" / "enemies.json").write_text("{broken", encoding="utf-8")
    errors = arch.check_tree(repo)
    assert any("enemies.json" in e and "invalid JSON" in e for e in errors)


def test_unexpected_init_file_is_rejected(tmp_path):
    repo = _make_repo(tmp_path)
    stray = repo / "__init__.py"
    stray.write_text("", encoding="utf-8")
    errors = arch.check_tree(repo)
    assert any("__init__.py" in e and "unexpected package marker" in e for e in errors)


def test_local_worktree_checkout_is_ignored(tmp_path):
    repo = _make_repo(tmp_path)
    nested = repo / ".worktrees" / "feature" / "game" / "src" / "core"
    nested.mkdir(parents=True)
    (nested / "__init__.py").write_text("", encoding="utf-8")
    errors = arch.check_tree(repo)
    assert not any("unexpected package marker" in e for e in errors)
