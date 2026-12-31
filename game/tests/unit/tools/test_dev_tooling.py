"""Tests for the dev CLI sharding/isolation helpers (tools/test_shards.py)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import dev  # noqa: E402
import release_version  # noqa: E402
import test_impact as impact  # noqa: E402
import test_shards as shards  # noqa: E402


def test_resolve_parallel_accepts_positive_int_and_auto(monkeypatch):
    monkeypatch.setattr(shards.os, "cpu_count", lambda: 6)
    assert shards.resolve_parallel(4) == 4
    assert shards.resolve_parallel("4") == 4
    assert shards.resolve_parallel("auto") == 6
    assert shards.resolve_parallel("auto", cap=3) == 3
    assert shards.resolve_parallel(2, cap=1) == 2
    assert shards.auto_worker_count() == 6
    monkeypatch.setattr(shards.os, "cpu_count", lambda: None)
    assert shards.auto_worker_count() == 1
    with pytest.raises(ValueError):
        shards.resolve_parallel(0)
    with pytest.raises(ValueError):
        shards.resolve_parallel("bad")
    with pytest.raises(ValueError):
        shards.resolve_parallel(True)
    assert shards.resolve_parallel(None) == 1


def test_discover_pytest_items_expands_directories_and_preserves_node_ids(tmp_path):
    (tmp_path / "game/tests/unit/core").mkdir(parents=True)
    (tmp_path / "game/tests/unit/core/test_alpha.py").write_text("def test_a():\n    assert True\n", encoding="utf-8")
    (tmp_path / "game/tests/unit/core/helper.py").write_text("VALUE = 1\n", encoding="utf-8")
    (tmp_path / "game/tests/unit/core/test_beta.py").write_text(
        "def test_one():\n    assert True\n\ndef test_two():\n    assert True\n",
        encoding="utf-8",
    )
    items = shards.discover_pytest_items(
        tmp_path,
        ["game/tests/unit/core", "game/tests/unit/core/test_alpha.py::test_a", "missing/file.py"],
    )
    assert items == [
        "game/tests/unit/core/test_alpha.py",
        "game/tests/unit/core/test_alpha.py::test_a",
        "game/tests/unit/core/test_beta.py",
        "missing/file.py",
    ]
    assert shards.pytest_item_weight(tmp_path, "game/tests/unit/core/test_beta.py") > 20
    assert shards.pytest_item_weight(tmp_path, "missing.py") == 1


def test_plan_shards_balances_items_deterministically():
    items = ["a", "b", "c", "d", "e"]
    weights = {"a": 10, "b": 8, "c": 5, "d": 3, "e": 2}
    planned = shards.plan_shards(items, 2, weights)
    assert len(planned) == 2
    assert sorted(item for bucket in planned for item in bucket) == items
    assert planned[0] == ["a", "d", "e"]
    assert planned[1] == ["b", "c"]
    assert shards.plan_shards(list(reversed(items)), 2, weights) == planned
    assert shards.plan_shards(items, 10, weights) == [["a"], ["b"], ["c"], ["d"], ["e"]]
    assert shards.plan_shards([], 3) == []
    with pytest.raises(ValueError):
        shards.plan_shards(items, 0)


def test_discover_and_filter_godot_test_files(tmp_path):
    (tmp_path / "tests/unit").mkdir(parents=True)
    (tmp_path / "tests/unit/alpha_test.gd").write_text(
        "extends RefCounted\nfunc test_one() -> void:\n\tpass\n",
        encoding="utf-8",
    )
    (tmp_path / "tests/unit/beta_test.gd").write_text(
        "extends RefCounted\nfunc test_two() -> void:\n\tpass\n",
        encoding="utf-8",
    )
    (tmp_path / "tests/unit/helper.gd").write_text("extends RefCounted\n", encoding="utf-8")
    files = shards.discover_godot_files(tmp_path)
    assert files == ["res://tests/unit/alpha_test.gd", "res://tests/unit/beta_test.gd"]
    assert shards.discover_godot_files(tmp_path, ["res://tests/unit"]) == files
    assert shards.discover_godot_files(tmp_path, ["tests/missing"]) == []
    assert shards.godot_filtered_files(tmp_path, files, "") == files
    assert shards.godot_filtered_files(tmp_path, files, "TEST_ONE") == ["res://tests/unit/alpha_test.gd"]
    assert shards.godot_filtered_files(tmp_path, files, "alpha_test.gd::test_one") == [
        "res://tests/unit/alpha_test.gd"
    ]
    assert shards.godot_filtered_files(tmp_path, files, "no_match") == []
    assert shards.godot_file_weight(tmp_path, files[0]) >= 1


def test_plan_godot_shards_uses_weights_and_covers_all_files(tmp_path):
    (tmp_path / "tests/unit").mkdir(parents=True)
    (tmp_path / "tests/unit/a_test.gd").write_text(
        "extends RefCounted\nfunc test_1() -> void:\n\tpass\nfunc test_2() -> void:\n\tpass\n",
        encoding="utf-8",
    )
    (tmp_path / "tests/unit/b_test.gd").write_text(
        "extends RefCounted\nfunc test_1() -> void:\n\tpass\n",
        encoding="utf-8",
    )
    files = shards.discover_godot_files(tmp_path)
    planned = shards.plan_godot_shards(
        tmp_path,
        files,
        2,
        weights={"res://tests/unit/a_test.gd": 100, "res://tests/unit/b_test.gd": 1},
    )
    assert planned == [
        ["res://tests/unit/a_test.gd"],
        ["res://tests/unit/b_test.gd"],
    ]


def test_runner_summary_and_aggregation_require_complete_summaries():
    out = "PASS x\nSUMMARY passed=3 failed=1 total=4 files=2\nerror tail\n"
    assert shards.runner_summary(out) == {"passed": 3, "failed": 1, "total": 4, "files": 2}
    assert shards.runner_summary("no summary here") is None
    results = [
        {"exit_code": 0, "stdout": "SUMMARY passed=3 failed=0 total=3 files=2\n", "stderr": ""},
        {"exit_code": 0, "stdout": "noise\nSUMMARY passed=4 failed=0 total=4 files=3\n", "stderr": ""},
    ]
    aggregate = shards.aggregate_runner_results(results)
    assert aggregate["ok"] is True
    assert aggregate["passed"] == 7
    assert aggregate["failed"] == 0
    assert aggregate["files"] == 5
    assert aggregate["shards"] == 2

    failed = shards.aggregate_runner_results(
        [
            {"exit_code": 1, "stdout": "SUMMARY passed=2 failed=1 total=3 files=1\n", "stderr": ""},
            {"exit_code": 0, "stdout": "SUMMARY passed=1 failed=0 total=1 files=1\n", "stderr": ""},
        ]
    )
    assert failed["ok"] is False
    assert failed["failed"] == 1

    missing = shards.aggregate_runner_results([{"exit_code": 0, "stdout": "boom", "stderr": ""}])
    assert missing["ok"] is False
    assert missing["missing_summary"] == [0]

    empty = shards.aggregate_runner_results([])
    assert empty["ok"] is False
    zero = shards.aggregate_runner_results(
        [{"exit_code": 0, "stdout": "SUMMARY passed=0 failed=0 total=0 files=0\n", "stderr": ""}]
    )
    assert zero["ok"] is False


def test_merge_timings_accumulates_files_and_tests_and_ignores_bad_values():
    merged = shards.merge_timings(
        [
            {"files": {"a": 10.0, "b": 5}, "tests": {"a::t1": 7.0}},
            {"files": {"a": 2.5, "c": "bad"}, "tests": {"b::t2": "3.5"}},
            "not-a-dict",
            {"files": "nope", "tests": None},
        ]
    )
    assert merged == {"files": {"a": 12.5, "b": 5.0}, "tests": {"a::t1": 7.0, "b::t2": 3.5}}
    assert shards.merge_timings([]) == {"files": {}, "tests": {}}


def test_game_source_tracing_classification_is_conservative(tmp_path):
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/test_build_textures.py") is False
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/test_build_3d_assets.py") is False
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/test_ww1_audio_manifest.py") is False
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/test_playtest_check.py") is True
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/test_repo_guardrails.py") is True
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/core/test_mercenary_v4.py") is True
    assert shards.item_touches_game_source(REPO_ROOT, "game/tests/unit/tools/missing.py") is True

    tools = tmp_path / "tools"
    tests = tmp_path / "game/tests/unit/tools"
    tools.mkdir(parents=True)
    tests.mkdir(parents=True)
    (tools / "plain_tool.py").write_text("VALUE = 1\n", encoding="utf-8")
    (tools / "source_tool.py").write_text(
        "import sys\nfrom pathlib import Path\n"
        "sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'game/src'))\n"
        "from content import loaders\n",
        encoding="utf-8",
    )
    (tests / "test_plain_tool.py").write_text("import plain_tool\n", encoding="utf-8")
    (tests / "test_source_tool.py").write_text("import source_tool\n", encoding="utf-8")
    assert shards.item_touches_game_source(tmp_path, "game/tests/unit/tools/test_plain_tool.py") is False
    assert shards.item_touches_game_source(tmp_path, "game/tests/unit/tools/test_source_tool.py") is True
    (tests / "test_broken.py").write_text("def broken(:\n", encoding="utf-8")
    assert shards.item_touches_game_source(tmp_path, "game/tests/unit/tools/test_broken.py") is True


def test_isolated_user_data_env_redirects_platform_user_dirs(tmp_path):
    base = {"PATH": "/bin", "APPDATA": "old", "HOME": "/home/old", "XDG_DATA_HOME": "/old/xdg"}
    target = str((tmp_path / "shard").resolve())
    for platform_name in ("win32", "linux", "darwin"):
        env = shards.isolated_user_data_env(base, tmp_path / "shard", platform_name)
        assert env["APPDATA"] == target
        assert env["XDG_DATA_HOME"] == target
        assert env["HOME"] == target
        assert env["PATH"] == "/bin"
    assert base["APPDATA"] == "old" and base["HOME"] == "/home/old"


def test_dev_verify_runs_checks_and_reports_failures_in_order(monkeypatch, capsys):
    calls = []

    def fake_run(cmd, capture=True, env=None, timeout=1800):
        calls.append(tuple(cmd))
        if "check_architecture.py" in cmd[-1] or cmd[-1].endswith("check_architecture.py"):
            return 1, "", "bad architecture"
        if cmd[-1].endswith("validate_content.py"):
            return 0, "PASS content validation", ""
        return 0, "", ""

    monkeypatch.setattr(dev, "run_command", fake_run)
    assert dev.verify() == 1
    captured = capsys.readouterr()
    output = captured.out + captured.err
    assert "FAIL Repository guardrails" in output
    assert "bad architecture" in output
    assert "PASS content validation" in output
    assert "FAIL static verification failed" in output
    assert len(calls) == 5

    monkeypatch.setattr(dev, "run_command", lambda cmd, **kwargs: (0, "ok", ""))
    assert dev.verify() == 0
    assert "PASS All static checks passed" in capsys.readouterr().out


def test_resolve_pytest_targets_uses_changed_plan(monkeypatch, capsys):
    plan = impact.plan_impact(["game/src/core/mercenary.py"], REPO_ROOT)
    monkeypatch.setattr(dev, "_changed_plan", lambda base: (["game/src/core/mercenary.py"], plan))
    targets, active = dev._resolve_pytest_targets([], True, None)
    assert active is True
    assert "game/tests/unit/core/test_mercenary_v4.py" in targets
    assert "Python test file" in capsys.readouterr().out

    empty_plan = impact.plan_impact(["docs/PLAYTEST.md"], REPO_ROOT)
    monkeypatch.setattr(dev, "_changed_plan", lambda base: (["docs/PLAYTEST.md"], empty_plan))
    targets, active = dev._resolve_pytest_targets([], True, None)
    assert targets
    assert all("test_release_docs" in item or "test_next_era" in item for item in targets)

    full_plan = impact.plan_impact(["mystery/file.bin"], REPO_ROOT)
    monkeypatch.setattr(dev, "_changed_plan", lambda base: (["mystery/file.bin"], full_plan))
    targets, active = dev._resolve_pytest_targets([], True, None)
    assert targets == dev.DEFAULT_PYTEST_TARGETS
    assert "full Python suite" in capsys.readouterr().out

    monkeypatch.setattr(dev, "_changed_plan", lambda base: ([], impact.plan_impact([], REPO_ROOT)))
    targets, active = dev._resolve_pytest_targets([], True, None)
    assert targets == []
    assert "No changed paths" in capsys.readouterr().out


def test_dev_test_serial_and_parallel_dispatch(monkeypatch, capsys):
    recorded = []

    def fake_run_command(cmd, capture=True, env=None, timeout=1800):
        recorded.append(list(cmd))
        return 0, "", ""

    monkeypatch.setattr(dev, "run_command", fake_run_command)
    assert dev.test(["game/tests/unit/tools/test_test_impact.py"], parallel=1, quiet=True, fail_fast=True) == 0
    assert recorded[0][:4] == [sys.executable, "-m", "pytest", "game/tests/unit/tools/test_test_impact.py"]
    assert "-v" not in recorded[0] and "-x" in recorded[0]

    captured = {}

    def fake_parallel(commands, envs, timeout=1800, **kwargs):
        captured["commands"] = commands
        captured["envs"] = envs
        return [
            {"exit_code": 0, "stdout": "1 passed in 0.1s\n", "stderr": "", "elapsed": 0.2}
            for _ in commands
        ]

    monkeypatch.setattr(dev, "_run_parallel_subprocesses", fake_parallel)
    assert dev.test(["a.py", "b.py", "c.py"], parallel=2, quiet=False) == 0
    assert len(captured["commands"]) == 3
    merged_items = sorted(
        item
        for cmd in captured["commands"]
        for item in cmd[3 : cmd.index("--tb=short")]
    )
    assert merged_items == ["a.py", "b.py", "c.py"]
    output = capsys.readouterr().out
    assert "PASS python tests: 3 passed, 0 skipped" in output

    def fake_fail(commands, envs, timeout=1800, **kwargs):
        return [
            {"exit_code": 1, "stdout": "1 failed in 0.3s\n", "stderr": "traceback", "elapsed": 0.3}
            for _ in commands
        ]

    monkeypatch.setattr(dev, "_run_parallel_subprocesses", fake_fail)
    assert dev.test(["a.py", "b.py"], parallel=2) == 1
    failure_output = capsys.readouterr().out
    assert "FAIL pytest task" in failure_output
    assert "FAIL python tests: 0 passed" in failure_output


def test_coverage_commands_and_success_failure_paths(monkeypatch, capsys, tmp_path):
    items = ["game/tests/unit/tools/test_dev_tooling.py", "game/tests/unit/tools/test_test_impact.py"]
    commands = dev._coverage_commands(items, 2, tmp_path / "cov")
    assert len(commands) == 2
    for cmd in commands:
        assert cmd[:5] == [sys.executable, "-m", "coverage", "run", "--rcfile"]
        assert "--parallel-mode" in cmd and "-m" in cmd and "pytest" in cmd
        assert str(tmp_path / "cov" / ".coverage") in cmd
    seen_items = sorted(item for cmd in commands for item in cmd[cmd.index("pytest") + 1 : -1])
    assert seen_items == sorted(items)

    recorded = []

    def fake_run(cmd, capture=True, env=None, timeout=1800):
        recorded.append((list(cmd), capture))
        return 0, "", ""

    monkeypatch.setattr(dev, "run_command", fake_run)
    assert dev.coverage(parallel=1) == 0
    assert "PASS coverage gate" in capsys.readouterr().out
    assert recorded[0][0][3] == "run"
    assert recorded[0][1] is False
    assert recorded[1][0][3] == "combine"
    assert recorded[2][0][3] == "report"

    recorded.clear()

    def fake_fail(cmd, capture=True, env=None, timeout=1800):
        recorded.append((list(cmd), capture))
        if cmd[3] == "run":
            return 1, "", ""
        return 0, "", ""

    monkeypatch.setattr(dev, "run_command", fake_fail)
    assert dev.coverage(parallel=1) == 1
    assert [cmd[3] for cmd, _ in recorded] == ["run"]
    assert "FAIL coverage test run" in capsys.readouterr().out

    monkeypatch.setattr(dev, "run_command", lambda cmd, **kwargs: (0, "", ""))
    parallel_cmds = []

    def fake_parallel(commands, envs, timeout=1800, **kwargs):
        parallel_cmds.extend(commands)
        return [
            {"exit_code": 0, "stdout": "ok", "stderr": "", "elapsed": 0.1}
            for _ in commands
        ]

    monkeypatch.setattr(dev, "_run_parallel_subprocesses", fake_parallel)
    assert dev.coverage(parallel=2) == 0
    assert len(parallel_cmds) >= 2
    assert any(
        cmd[:3] == [sys.executable, "-m", "coverage"] and "--parallel-mode" in cmd
        for cmd in parallel_cmds
    )
    assert any(cmd[:3] == [sys.executable, "-m", "pytest"] for cmd in parallel_cmds)
    assert all("pytest" in cmd and "-q" in cmd for cmd in parallel_cmds)


def test_godot_command_timings_and_parallel_aggregation(monkeypatch, capsys, tmp_path):
    cmd = dev._godot_command(
        "godot",
        ["res://tests/unit/a_test.gd"],
        "filter",
        tmp_path / "timings.json",
        allow_empty=True,
    )
    assert "--headless" in cmd and "--file" in cmd and "res://tests/unit/a_test.gd" in cmd
    assert "--filter" in cmd and "--timings-json" in cmd and "--allow-empty" in cmd
    assert cmd[-1] == "--allow-empty"

    dev._print_timings(
        {"files": {"a": 2000.0, "b": 5000.0}, "tests": {"a::t": 1500.0}},
        2,
    )
    printed = capsys.readouterr().out
    assert "Slowest GDScript files (top 2)" in printed
    assert printed.index("b") < printed.index("a")
    assert "Slowest GDScript tests" in printed

    timing_a = tmp_path / "a.json"
    timing_b = tmp_path / "b.json"
    timing_a.write_text(json.dumps({"files": {"a": 10}, "tests": {"a::t": 4}}), encoding="utf-8")
    timing_b.write_text(json.dumps({"files": {"b": 20}, "tests": {"b::t": 9}}), encoding="utf-8")
    merged = dev._read_timings([timing_a, timing_b, tmp_path / "missing.json"])
    assert merged == {"files": {"a": 10.0, "b": 20.0}, "tests": {"a::t": 4.0, "b::t": 9.0}}

    captured = {}

    def fake_parallel(commands, envs, timeout=1800, **kwargs):
        captured["commands"] = commands
        captured["envs"] = envs
        return [
            {
                "exit_code": 0,
                "stdout": f"PASS x\nSUMMARY passed={index + 1} failed=0 total={index + 1} files=1\n",
                "stderr": "",
                "elapsed": 1.5,
            }
            for index, _ in enumerate(commands)
        ]

    monkeypatch.setattr(dev, "_resolve_godot_bin", lambda explicit: "C:/fake/godot.exe")
    monkeypatch.setattr(dev, "_run_parallel_subprocesses", fake_parallel)
    code = dev.godot_test(
        None,
        parallel=2,
        files=["res://tests/unit/a_test.gd", "res://tests/unit/b_test.gd"],
    )
    assert code == 0
    assert len(captured["commands"]) == 2
    output = capsys.readouterr().out
    assert "PASS godot tests: 3 passed, 0 failed, 2 files" in output
    assert captured["envs"][0]["APPDATA"] != captured["envs"][1]["APPDATA"]
    assert captured["envs"][0]["XDG_DATA_HOME"] != captured["envs"][1]["XDG_DATA_HOME"]

    def fake_missing(commands, envs, timeout=1800, **kwargs):
        return [{"exit_code": 0, "stdout": "PASS no summary", "stderr": "", "elapsed": 0.1} for _ in commands]

    monkeypatch.setattr(dev, "_run_parallel_subprocesses", fake_missing)
    assert dev.godot_test(None, parallel=1, files=["res://tests/unit/a_test.gd"]) == 1
    failed_output = capsys.readouterr().out
    assert "FAIL godot tests" in failed_output and "missing SUMMARY" in failed_output


def test_godot_test_changed_and_missing_godot_paths(monkeypatch, capsys):
    docs_plan = impact.plan_impact(["docs/PLAYTEST.md"], REPO_ROOT)
    monkeypatch.setattr(dev, "_changed_plan", lambda base: (["docs/PLAYTEST.md"], docs_plan))
    assert dev.godot_test(None, changed=True) == 0
    assert "No GDScript tests impacted" in capsys.readouterr().out

    ui_plan = impact.plan_impact(["game/src/ui/ui_theme.gd"], REPO_ROOT)
    monkeypatch.setattr(dev, "_changed_plan", lambda base: (["game/src/ui/ui_theme.gd"], ui_plan))
    monkeypatch.setattr(dev, "_resolve_godot_bin", lambda explicit: None)
    assert dev.godot_test(None, changed=True) == 1
    assert "Godot executable not found" in capsys.readouterr().out

    monkeypatch.setattr(dev, "_resolve_godot_bin", lambda explicit: "C:/fake/godot.exe")
    assert dev.godot_test(None, files=["res://tests/unit/a_test.gd"], filter_text="no_match_filter") == 1
    assert "no tests matched filter" in capsys.readouterr().out


def test_quick_runs_scoped_steps_and_honors_skip_godot(monkeypatch, capsys):
    calls = []

    monkeypatch.setattr(dev, "verify", lambda: calls.append(("verify",)) or 0)
    monkeypatch.setattr(
        dev,
        "test",
        lambda targets, **kwargs: calls.append(("test", tuple(targets), kwargs)) or 0,
    )
    monkeypatch.setattr(
        dev,
        "godot_test",
        lambda godot_bin, **kwargs: calls.append(("godot", godot_bin, kwargs)) or 0,
    )
    monkeypatch.setattr(dev, "run_harness", lambda: calls.append(("harness",)) or 0)
    monkeypatch.setattr(
        dev,
        "net_smoke",
        lambda godot_bin, launch, auto, mode="lobby": calls.append(("net", mode)) or 0,
    )
    monkeypatch.setattr(dev, "_resolve_godot_bin", lambda explicit: "C:/fake/godot.exe")

    assert dev.quick(["game/src/core/mercenary.py"], parallel=2) == 0
    assert calls[0] == ("verify",)
    assert calls[1][0] == "test"
    assert "game/tests/unit/core/test_mercenary_v4.py" in calls[1][1]
    assert all(call[0] != "godot" for call in calls)
    assert "PASS quick" in capsys.readouterr().out

    calls.clear()
    assert dev.quick(["game/src/net/session_net.gd"], parallel=2) == 0
    kinds = [call[0] for call in calls]
    assert kinds == ["verify", "godot", "harness", "net", "net"]
    assert calls[3][1] == "lobby" and calls[4][1] == "mission"
    assert calls[1][2]["files"] == ["res://" + path for path in impact.plan_impact(["game/src/net/session_net.gd"], REPO_ROOT).godot_files]
    assert "PASS quick" in capsys.readouterr().out

    calls.clear()
    assert dev.quick(["game/src/net/transport.py"], parallel=2) == 0
    kinds = [call[0] for call in calls]
    assert kinds == ["verify", "test", "godot", "harness", "net", "net"]

    calls.clear()
    assert dev.quick(["game/src/ui/ui_theme.gd"], skip_godot=True) == 0
    output = capsys.readouterr().out
    assert "SKIP godot tests" in output
    assert any(call[0] == "godot" for call in calls) is False

    monkeypatch.setattr(dev, "verify", lambda: 1)
    calls.clear()
    assert dev.quick(["game/src/core/mercenary.py"]) == 1
    assert calls == [("verify",)] or calls == []
    assert "FAIL quick" in capsys.readouterr().out


def test_impact_command_json_and_text(monkeypatch, capsys):
    assert dev.impact_command(["game/src/core/mercenary.py"], json_output=True) == 0
    payload = json.loads(capsys.readouterr().out)
    assert payload["static"] is True
    assert "game/tests/unit/core/test_mercenary_v4.py" in payload["python_paths"]

    monkeypatch.setattr(dev.test_impact, "git_changed_paths", lambda root, base: ["docs/PLAYTEST.md"])
    assert dev.impact_command([], base="main") == 0
    text = capsys.readouterr().out
    assert "docs/PLAYTEST.md" in text and "Impact plan:" in text


def test_ci_runs_full_python_suite_once_under_coverage():
    ci = (REPO_ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
    assert "unit-integration" not in ci
    assert ci.count("python tools/dev.py coverage") == 1
    assert "python tools/dev.py godot-test" in ci
    assert "python -m pytest game/tests/unit game/tests/integration" not in ci
    assert "needs: [static, coverage, multiplayer, godot, windows-scripts]" in ci
    assert 'test "${{ needs.coverage.result }}" = "success"' in ci
    assert "python tools/dev.py net-smoke --auto" in ci
    assert "python tools/dev.py net-smoke --auto --mode mission" in ci


def test_release_version_increments_highest_playtest_tag():
    assert release_version.next_release_version([]) == "0.1.0-playtest.1"
    assert (
        release_version.next_release_version(
            [
                "v0.1.0-playtest.16",
                "v0.1.0-playtest.18",
                "v0.1.0-playtest.17",
                "not-a-release",
                "v9.9.9",
            ]
        )
        == "0.1.0-playtest.19"
    )
    assert release_version.next_release_version(["v0.2.0-playtest.2"]) == "0.2.0-playtest.3"
    assert (
        release_version.next_release_version(
            ["v0.1.0-playtest.9", "v0.2.0-playtest.1"]
        )
        == "0.2.0-playtest.2"
    )
    assert (
        release_version.next_release_version(
            ["v0.1.0-playtest.4", "v0.2.0-playtest.1"], base="0.3.0"
        )
        == "0.3.0-playtest.1"
    )
    assert release_version.next_release_version(["v0.2.0-playtest.1"], base="0.2.0") == "0.2.0-playtest.2"
    assert release_version.next_release_tag(["v0.1.0-playtest.18"]) == "v0.1.0-playtest.19"
    assert release_version.latest_release_version(["v0.1.0-playtest.18", "v0.2.0-playtest.1"]) == "0.2.0-playtest.1"
    assert release_version.latest_release_version(["bogus"]) is None
    with pytest.raises(ValueError):
        release_version.next_release_version([], base="not-a-base")


def test_release_version_cli_reads_git_tags(tmp_path, capsys):
    subprocess.run(["git", "init", "-q"], cwd=tmp_path, check=True)
    subprocess.run(["git", "config", "user.email", "tests@example.invalid"], cwd=tmp_path, check=True)
    subprocess.run(["git", "config", "user.name", "Tests"], cwd=tmp_path, check=True)
    (tmp_path / "README.md").write_text("fixture\n", encoding="utf-8")
    subprocess.run(["git", "add", "README.md"], cwd=tmp_path, check=True)
    subprocess.run(["git", "commit", "-q", "-m", "init"], cwd=tmp_path, check=True)
    subprocess.run(["git", "tag", "v0.1.0-playtest.18"], cwd=tmp_path, check=True)

    assert release_version.main(["--next", "--repo-root", str(tmp_path)]) == 0
    assert capsys.readouterr().out.strip() == "0.1.0-playtest.19"
    assert release_version.main(["--latest", "--repo-root", str(tmp_path)]) == 0
    assert capsys.readouterr().out.strip() == "0.1.0-playtest.18"


def test_release_job_derives_incremented_version_from_tags_on_main_merge():
    ci = (REPO_ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
    # On merge to main the release job derives the next playtest version from
    # existing v<base>-playtest.<N> tags (no VERSION in repository files and no
    # commit back to main), builds with that generated version, and publishes a
    # fresh release. It never overwrites a prior release: if the tag already
    # exists (concurrent merge) it skips publishing with a notice.
    assert "--clobber" not in ci
    assert "gh release view" in ci
    assert "gh release create" in ci
    assert "tools/release_version.py" in ci
    assert "--next" in ci
    assert "fetch-depth: 0" in ci
    assert "cancel-in-progress: ${{ github.event_name == 'pull_request' }}" in ci
    assert "git push origin main" not in ci
    assert "[skip ci]" not in ci
    assert '--version "${VERSION}"' in ci
    assert "::notice::Derived next release version from tags" in ci
    # Fallback for concurrent merges: existing tag is skipped, never overwritten.
    assert "Release tag ${TAG} already exists (concurrent merge published it); skipping publish" in ci


def test_release_job_retries_transient_github_api_failures():
    ci = (REPO_ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
    # The publish step must survive transient GitHub Releases API 5xx / network
    # errors (surfaced as "HTTP 500 (...)" on the release publish PATCH) with a
    # bounded retry + exponential backoff, instead of failing the release
    # outright. A deterministic client error (404/422) is never retried, and the
    # tag-uniqueness guarantee is unchanged.
    assert "gh_retry_transient()" in ci
    assert "max_attempts" in ci
    assert "HTTP 5[0-9][0-9]" in ci
    assert "delay=$((delay * 2))" in ci
    assert "--clobber" not in ci


def test_test_loop_speedup_docs_cover_parallel_and_scoped_commands():
    commands = (REPO_ROOT / "docs/context/COMMANDS.md").read_text(encoding="utf-8")
    report_path = REPO_ROOT / "docs/design/TEST_LOOP_SPEEDUP.md"
    assert report_path.is_file()
    report = report_path.read_text(encoding="utf-8")
    for phrase in ("--parallel", "--changed", "quick", "impact"):
        assert phrase in commands
        assert phrase in report
    assert "TEST_LOOP_SPEEDUP.md" in commands
    assert "unit-integration" not in (REPO_ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
    checklist = (REPO_ROOT / "docs/RELEASE_CHECKLIST.md").read_text(encoding="utf-8")
    assert "python tools/dev.py quick --changed" in checklist
    agents = (REPO_ROOT / "AGENTS.md").read_text(encoding="utf-8")
    assert "python tools/dev.py quick --changed" in agents
    assert "python tools/dev.py coverage" in agents


def test_net_smoke_uses_isolated_envs_and_no_user_data_dir_flag(monkeypatch, capsys):
    recorded = []

    class FakeProc:
        def __init__(self, cmd, cwd, stdout, stderr, text, env):
            recorded.append((list(cmd), env))
            stdout.write("NET_SMOKE PASS\nNET_SMOKE mission_result=completed\n")
            stdout.flush()
            self.code = 0

        def wait(self, timeout=None):
            return self.code

        def kill(self):
            self.code = -1

    monkeypatch.setattr(dev, "_resolve_godot_bin", lambda explicit: "C:/fake/godot.exe")
    monkeypatch.setattr(dev.subprocess, "Popen", FakeProc)
    monkeypatch.setattr(dev.time, "sleep", lambda seconds: None)
    base = Path(dev.os.environ.get("TEMP", str(REPO_ROOT))) / "janus-net-smoke"
    for name in ("host.out.txt", "host.err.txt", "client.out.txt", "client.err.txt"):
        try:
            (base / name).write_text("", encoding="utf-8")
        except OSError:
            pass

    assert dev.net_smoke("C:/fake/godot.exe", False, True, "mission") == 0
    assert len(recorded) == 2
    for cmd, env in recorded:
        assert "--user-data-dir" not in cmd
        assert env.get("APPDATA") != dev.os.environ.get("APPDATA")
        assert env.get("HOME") != dev.os.environ.get("HOME")
        assert env.get("XDG_DATA_HOME") != dev.os.environ.get("XDG_DATA_HOME")
    assert recorded[0][1].get("APPDATA") != recorded[1][1].get("APPDATA")
    assert "PASS net smoke" in capsys.readouterr().out

    recorded.clear()
    assert dev.net_smoke("C:/fake/godot.exe", False, False, "lobby") == 0
    manual = capsys.readouterr().out
    assert "--user-data-dir" not in manual
    assert "Host command" in manual and recorded == []
