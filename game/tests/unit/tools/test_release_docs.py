"""Truthfulness guards for README, playtest/release docs, and download page."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]


def _read(relative: str) -> str:
    return (REPO_ROOT / relative).read_text(encoding="utf-8")


def test_release_version_is_derived_from_tags_not_tracked_in_project_files():
    assert not (REPO_ROOT / "VERSION").exists(), "release version must not be stored in repository files"
    site = _read("site/index.html")
    for text in (
        site,
        _read("README.md"),
        _read("docs/PLAYTEST.md"),
        _read("docs/KNOWN_ISSUES.md"),
    ):
        assert "releases/latest" in text
    assert "0.1.0-playtest.19" not in site
    assert "0.1.0-playtest.19" not in _read("README.md")
    assert "Early playtest" in site or "early playtest" in site
    assert (
        "tools/release_version.py" in _read("docs/RELEASE_CHECKLIST.md")
        or "git tags" in _read("docs/RELEASE_CHECKLIST.md")
    )


def test_site_download_page_is_honest_about_early_build_state():
    site = _read("site/index.html")
    assert 'href="favicon.svg?v=2"' in site
    assert 'src="logo.svg?v=2"' in site
    assert 'href="Janus-Setup.exe"' in site
    assert 'id="known-issues"' in site
    assert "No recorded audio yet" in site
    assert "synthetic audio" in site.lower()
    assert "1-7" in site
    assert "1-6" not in site
    assert "docs/PLAYTEST.md" in site
    assert "docs/KNOWN_ISSUES.md" in site
    assert "no matchmaking" in site.lower() or "no matchmaking" in site
    assert "fallback" in site.lower()
    assert "%APPDATA%\\Godot\\app_userdata\\Janus" in site
    assert "issues" in site.lower()
    assert "signed" not in site.lower() or "unsigned" in site.lower()
    assert "WW1 active data/UI" in site
    assert "legacy WWII mission scene" in site
    assert "trench mission runtime" in site or "trench runtime" in site
    assert "Pointe du Hoc" not in site
    assert "Sainte-M" not in site


def test_readme_has_no_stale_duplicate_claims_and_links_truth_docs():
    readme = _read("README.md")
    assert readme.count("Active data/UI is the WW1 Somme/Ancre 1916 pivot") == 1
    assert "legacy mission scene" in readme
    assert "WW1 UI re-theme" in readme
    assert "3 contracts" not in readme
    assert "1 host + up to 6 clients" in readme
    assert "releases/latest" in readme
    for link in (
        "docs/PLAYTEST.md",
        "docs/KNOWN_ISSUES.md",
        "docs/RELEASE_CHECKLIST.md",
        "docs/RELEASE_NOTES.md",
        "docs/V1_BACKLOG.md",
        "docs/V1_AUDIT.md",
    ):
        assert link in readme
    assert "synthetic audio" in readme.lower()
    assert "recorded" in readme.lower()
    assert "reset --hard" in readme
    assert "54 models" in readme


def test_playtest_guide_covers_install_qa_diagnostics_and_manual_checklists():
    playtest = _read("docs/PLAYTEST.md")
    for required in (
        "tools/playtest_check.py",
        "tools/dev.py verify",
        "tools/dev.py coverage",
        "test_multiplayer.py",
        "net-smoke --auto --mode mission",
        "save --recover",
        "save.json.bak",
        "%APPDATA%\\Godot\\app_userdata\\Janus",
        "2-PC LAN",
        "Reference GPU",
        "Listening QA",
        "Accessibility",
        "Installer and updater",
        "synthetic audio",
        "git reset --hard",
        "main-archive",
    ):
        assert required in playtest, f"PLAYTEST missing {required!r}"


def test_known_issues_and_release_checklist_cover_actual_gaps_and_signoffs():
    known = _read("docs/KNOWN_ISSUES.md")
    for phrase in (
        "Audio/music/SFX",
        "Settings/accessibility",
        "Enemy AI",
        "Combat rules parity",
        "Equipment/economy",
        "Objectives/content",
        "Co-op networking limits",
        "Updater/installer validation",
        "Performance/visual QA",
        "Save/profile management",
        "Runtime flags",
        "playtest_check.py",
        "no telemetry",
    ):
        assert phrase.lower() in known.lower(), f"KNOWN_ISSUES missing {phrase!r}"

    checklist = _read("docs/RELEASE_CHECKLIST.md")
    for phrase in (
        "python tools/dev.py verify",
        "python tools/dev.py coverage",
        "python tools/dev.py quick --changed",
        "python tools/playtest_check.py release --out-dir dist",
        "tools/installer/Installer.cs",
        "csc.exe",
        "launch-hidden.vbs",
        "2-PC LAN",
        "Reference-GPU",
        "Listening QA",
        "clean Windows install",
        "ci-required",
    ):
        assert phrase.lower() in checklist.lower(), f"RELEASE_CHECKLIST missing {phrase!r}"


def test_site_installer_artifact_is_present_pe_executable():
    exe = REPO_ROOT / "site" / "Janus-Setup.exe"
    assert exe.is_file()
    blob = exe.read_bytes()
    assert blob[:2] == b"MZ"
    assert len(blob) > 50_000


def test_backlog_items_all_carry_truth_status_and_no_stale_checked_claims():
    backlog = _read("docs/V1_BACKLOG.md")
    items = re.findall(r"^- \[([ x])\] \*\*(V1-\d+)", backlog, flags=re.MULTILINE)
    item_ids = [item_id for _, item_id in items]
    assert len(items) >= 70, f"expected full backlog, found {len(items)} items"
    assert len(item_ids) == len(set(item_ids)), "duplicate backlog ids"
    for checkbox, item_id in items:
        assert checkbox in {" ", "x"}
    # Truth pass must document checked vs open with an evidence/status line.
    assert "Truth pass" in backlog or "truth pass" in backlog
    assert "Status (2026-12-27 truth pass):" in backlog
    checked = [item_id for checkbox, item_id in items if checkbox == "x"]
    assert checked, "no backlog items checked off"
    assert "V1-098" in checked
