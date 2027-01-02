"""Tests for changed-path impact mapping (tools/test_impact.py)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import test_impact as impact  # noqa: E402


def test_empty_changes_have_no_plan():
    plan = impact.plan_impact([], REPO_ROOT)
    assert plan.static is False
    assert plan.python_paths == ()
    assert plan.godot_files == ()
    assert plan.python_full is False
    assert plan.godot_full is False


def test_core_python_change_selects_core_tests_and_parity_tests():
    plan = impact.plan_impact(["game/src/core/ww1_sector.py"], REPO_ROOT)
    assert plan.static is True
    assert plan.python_full is False
    assert "game/tests/unit/core/test_ww1_sector.py" in plan.python_paths
    assert "game/tests/integration/core/test_paper_loop.py" in plan.python_paths
    assert plan.godot_files == ("tests/unit/ww1_python_parity_test.gd",)
    assert plan.godot_full is False
    assert plan.harness is False


def test_core_mercenary_change_includes_persistence_integration_tests():
    plan = impact.plan_impact(["game/src/core/mercenary.py"], REPO_ROOT)
    assert "game/tests/unit/core/test_mercenary_v4.py" in plan.python_paths
    assert "game/tests/integration/platform_services/test_mercenary_persistence.py" in plan.python_paths
    assert plan.godot_files == ()


def test_python_network_change_requests_harness_and_net_smoke():
    plan = impact.plan_impact(["game/src/net/transport.py"], REPO_ROOT)
    assert plan.harness is True
    assert plan.net_smoke is True
    assert plan.python_paths == (
        "game/tests/integration/core/test_paper_loop.py",
        "game/tests/unit/core/test_net_session.py",
    )
    assert "tests/unit/session_net_test.gd" in plan.godot_files


def test_godot_network_change_requests_harness_and_net_smoke():
    plan = impact.plan_impact(["game/src/net/session_net.gd"], REPO_ROOT)
    assert plan.harness is True
    assert plan.net_smoke is True
    assert set(plan.godot_files) == {
        "tests/unit/loading_screen_test.gd",
        "tests/unit/session_net_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    }


def test_content_era_profile_change_maps_python_and_godot_tests():
    plan = impact.plan_impact(["game/src/content/era_profiles.py"], REPO_ROOT)
    assert "game/tests/unit/content/test_era_profiles.py" in plan.python_paths
    assert "game/tests/integration/content/test_loaders_validation.py" in plan.python_paths
    assert set(plan.godot_files) == {
        "tests/unit/era_profiles_test.gd",
        "tests/unit/era_theme_tokens_test.gd",
    }


def test_platform_service_change_selects_save_and_persistence_tests():
    plan = impact.plan_impact(["game/src/platform_services/save.py"], REPO_ROOT)
    assert "game/tests/unit/platform_services/test_logging.py" in plan.python_paths
    assert "game/tests/integration/platform_services/test_save_service.py" in plan.python_paths
    assert "tests/unit/save_service_test.gd" in plan.godot_files


def test_godot_rules_and_ui_changes_map_to_targeted_files():
    rules_plan = impact.plan_impact(["game/src/rules/combat_rules.gd"], REPO_ROOT)
    assert "tests/unit/combat_rules_test.gd" in rules_plan.godot_files
    assert rules_plan.python_paths == ()
    assert rules_plan.godot_full is False

    ui_plan = impact.plan_impact(["game/src/ui/mission.gd"], REPO_ROOT)
    assert "tests/unit/mission_assault_defense_test.gd" in ui_plan.godot_files
    assert "tests/unit/mission_performance_test.gd" in ui_plan.godot_files
    assert ui_plan.godot_full is False

    app_plan = impact.plan_impact(["game/src/app/game_state.gd"], REPO_ROOT)
    assert "tests/unit/game_state_test.gd" in app_plan.godot_files
    assert "tests/unit/save_service_test.gd" in app_plan.godot_files


def test_unmapped_godot_source_falls_back_to_full_godot_suite():
    plan = impact.plan_impact(["game/src/ui/new_unmapped_screen.gd"], REPO_ROOT)
    assert plan.godot_full is True
    assert plan.godot_files == ()
    assert "game/src/ui/new_unmapped_screen.gd" in plan.unknown_paths


def test_tool_changes_map_to_focused_python_tests():
    plan = impact.plan_impact(["tools/build_textures.py"], REPO_ROOT)
    assert plan.python_paths == ("game/tests/unit/tools/test_build_textures.py",)
    assert plan.godot_files == ()
    assert plan.python_full is False

    dev_plan = impact.plan_impact(["tools/dev.py"], REPO_ROOT)
    assert set(dev_plan.python_paths) == {
        "game/tests/unit/tools/test_dev_tooling.py",
        "game/tests/unit/tools/test_playtest_check.py",
        "game/tests/unit/tools/test_release_docs.py",
    }
    assert "tests/unit/ui_theme_test.gd" not in dev_plan.godot_files


def test_unknown_tool_falls_back_to_full_python_suite():
    plan = impact.plan_impact(["tools/unknown_tool.py"], REPO_ROOT)
    assert plan.python_full is True
    assert plan.python_paths == ()
    assert plan.unknown_paths == ("tools/unknown_tool.py",)


def test_docs_and_workflow_changes_select_docs_and_tooling_tests():
    docs_plan = impact.plan_impact(["docs/PLAYTEST.md"], REPO_ROOT)
    assert docs_plan.static is True
    assert docs_plan.python_paths == (
        "game/tests/unit/tools/test_next_era_standards.py",
        "game/tests/unit/tools/test_release_docs.py",
    )
    assert docs_plan.godot_files == ()

    standards_plan = impact.plan_impact(["docs/design/ww1_standards.json"], REPO_ROOT)
    assert "game/tests/unit/tools/test_ww1_perf_budgets.py" in standards_plan.python_paths

    ci_plan = impact.plan_impact([".github/workflows/ci.yml"], REPO_ROOT)
    assert "game/tests/unit/tools/test_dev_tooling.py" in ci_plan.python_paths
    assert "game/tests/unit/tools/test_release_docs.py" in ci_plan.python_paths


def test_data_asset_and_godot_test_changes_select_expected_scopes():
    data_plan = impact.plan_impact(["game/data/missions.json"], REPO_ROOT)
    assert "game/tests/integration/content/test_maps_missions_validation.py" in data_plan.python_paths
    assert "tests/unit/content_service_test.gd" in data_plan.godot_files

    asset_plan = impact.plan_impact(["game/assets/eras/ww1/pocket/pocket.meta.json"], REPO_ROOT)
    assert asset_plan.python_paths == ("game/tests/unit/tools/test_ww1_pocket.py",)
    assert asset_plan.godot_files == ("tests/unit/ww1_terrain_field_test.gd",)

    gd_test_plan = impact.plan_impact(["tests/unit/ui_theme_test.gd"], REPO_ROOT)
    assert gd_test_plan.python_paths == ()
    assert gd_test_plan.godot_files == ("tests/unit/ui_theme_test.gd",)
    assert gd_test_plan.godot_full is False

    runner_plan = impact.plan_impact(["tests/framework/test_runner.gd"], REPO_ROOT)
    assert runner_plan.godot_full is True


def test_unknown_path_falls_back_to_full_suites_and_records_unknown():
    plan = impact.plan_impact(["mystery/file.bin"], REPO_ROOT)
    assert plan.static is True
    assert plan.python_full is True
    assert plan.godot_full is True
    assert plan.unknown_paths == ("mystery/file.bin",)


def test_paths_are_normalized_and_windows_separators_work():
    plan = impact.plan_impact([".\\game\\src\\core\\mercenary.py"], REPO_ROOT)
    assert "game/tests/unit/core/test_mercenary_v4.py" in plan.python_paths

    hidden = impact.plan_impact([".github\\workflows\\ci.yml"], REPO_ROOT)
    assert "game/tests/unit/tools/test_dev_tooling.py" in hidden.python_paths
    assert hidden.unknown_paths == ()


def test_git_changed_paths_uses_explicit_base_and_includes_untracked():
    calls = []

    def fake_run(cmd, cwd, capture_output, text, timeout):
        calls.append(tuple(cmd))
        args = cmd[1:]
        if args[:2] == ["diff", "--name-only"]:
            return subprocess.CompletedProcess(cmd, 0, "game\\src\\core\\mercenary.py\n", "")
        if args[:2] == ["ls-files", "--others"]:
            return subprocess.CompletedProcess(cmd, 0, "tools/new_tool.py\n", "")
        return subprocess.CompletedProcess(cmd, 1, "", "error")

    paths = impact.git_changed_paths(REPO_ROOT, base="main", runner=fake_run)
    assert paths == ["game/src/core/mercenary.py", "tools/new_tool.py"]
    assert calls[0][:4] == ("git", "diff", "--name-only", "--diff-filter=ACMD")
    assert calls[0][-2:] == ("main", "--")


def test_git_changed_paths_resolves_origin_main_merge_base():
    calls = []

    def fake_run(cmd, cwd, capture_output, text, timeout):
        calls.append(tuple(cmd))
        args = cmd[1:]
        if args[:1] == ["merge-base"]:
            if args[-1] == "origin/main":
                return subprocess.CompletedProcess(cmd, 0, "abc123\n", "")
            return subprocess.CompletedProcess(cmd, 1, "", "missing")
        if args[:2] == ["diff", "--name-only"]:
            return subprocess.CompletedProcess(cmd, 0, "docs/PLAYTEST.md\n", "")
        if args[:2] == ["ls-files", "--others"]:
            return subprocess.CompletedProcess(cmd, 0, "", "")
        return subprocess.CompletedProcess(cmd, 1, "", "error")

    paths = impact.git_changed_paths(REPO_ROOT, runner=fake_run)
    assert paths == ["docs/PLAYTEST.md"]
    assert calls[0][1:] == ("merge-base", "HEAD", "origin/main")
    assert calls[1][-2:] == ("abc123", "--")


def test_plan_formatting_and_json_are_transparent():
    plan = impact.plan_impact(["game/src/core/mercenary.py"], REPO_ROOT)
    text = impact.format_plan(plan, changed=["game/src/core/mercenary.py"])
    assert "Changed paths (1)" in text
    assert "Static verify" in text or "static verify" in text
    assert "GDScript tests: none" in text
    assert "Reasons:" in text
    payload = json.loads(impact.plan_json(plan, changed=["game/src/core/mercenary.py"]))
    assert payload["static"] is True
    assert payload["changed_paths"] == ["game/src/core/mercenary.py"]
    assert payload["python_full"] is False
    assert impact.plan_to_dict(plan)["harness"] is False
