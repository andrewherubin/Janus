"""Janus Development CLI

Local development commands for static checks, testing, and multiplayer scenarios.

Usage:
    python tools/dev.py verify
    python tools/dev.py test
    python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
    python tools/dev.py test --changed --base main
    python tools/dev.py coverage
    python tools/dev.py godot-test
    python tools/dev.py godot-test --parallel 2 --filter perf_overlay
    python tools/dev.py godot-test --godot "C:\\path\\to\\Godot_v4.8-stable_win64_console.exe"
    python tools/dev.py impact --changed
    python tools/dev.py quick --changed
    python tools/dev.py multi --clients 2
    python tools/dev.py test-multiplayer --clients 2
"""

from __future__ import annotations

import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import test_impact  # noqa: E402
import test_shards  # noqa: E402

HARNESS = REPO_ROOT / "game" / "tests" / "harness" / "test_multiplayer.py"
COVERAGERC = REPO_ROOT / ".coveragerc"
DEFAULT_PYTEST_TARGETS = ["game/tests/unit", "game/tests/integration"]


def run_command(
    cmd: List[str],
    capture: bool = True,
    env: Optional[Dict[str, str]] = None,
    timeout: int = 1800,
) -> Tuple[int, str, str]:
    """Run a command from the repo root and return (exit_code, stdout, stderr)."""
    try:
        result = subprocess.run(
            cmd,
            cwd=REPO_ROOT,
            capture_output=capture,
            text=True,
            timeout=timeout,
            env=env,
        )
        return result.returncode, result.stdout or "", result.stderr or ""
    except subprocess.TimeoutExpired:
        return -1, "", f"Command timed out: {' '.join(cmd)}"
    except Exception as exc:
        return -1, "", str(exc)


def _report_failure(label: str, code: int, stdout: str, stderr: str) -> None:
    print(f"FAIL {label} (exit {code})")
    if stdout:
        print(stdout)
    if stderr:
        print(stderr, file=sys.stderr)


def _tail(text: str, max_lines: int = 160) -> str:
    lines = text.splitlines()
    if len(lines) <= max_lines:
        return text
    omitted = len(lines) - max_lines
    return f"... ({omitted} earlier lines omitted)\n" + "\n".join(lines[-max_lines:])


def _failure_excerpt(text: str, max_tail_lines: int = 80) -> str:
    lines = text.splitlines()
    selected: set[int] = set()
    for index, line in enumerate(lines):
        if (
            line.startswith("FAIL ")
            or line.startswith("ERROR:")
            or "SCRIPT ERROR" in line
            or line.startswith("    ")
        ):
            start = max(0, index - 1)
            stop = min(len(lines), index + 5)
            selected.update(range(start, stop))
    for index in range(max(0, len(lines) - max_tail_lines), len(lines)):
        selected.add(index)
    if not selected:
        return text
    ordered = sorted(selected)
    rendered: List[str] = []
    previous = -1
    for index in ordered:
        if previous >= 0 and index > previous + 1:
            rendered.append(f"... ({index - previous - 1} lines omitted)")
        rendered.append(lines[index])
        previous = index
    return "\n".join(rendered)


def _run_gate(label: str, cmd: List[str]) -> bool:
    code, stdout, stderr = run_command(cmd)
    if code != 0:
        _report_failure(label, code, stdout, stderr)
        return False
    if stdout.strip():
        print(stdout.strip())
    return True


def verify() -> int:
    """Compile Python, run repository guardrails, and validate content in parallel."""
    checks = [
        (
            "Python compile check",
            [sys.executable, "-m", "compileall", "-q", "game/src", "game/tests", "tools"],
        ),
        (
            "Repository guardrails",
            [sys.executable, str(REPO_ROOT / "tools" / "check_architecture.py")],
        ),
        (
            "Content validation",
            [sys.executable, str(REPO_ROOT / "tools" / "validate_content.py")],
        ),
        (
            "Next-era standards validation",
            [sys.executable, str(REPO_ROOT / "tools" / "validate_standards.py")],
        ),
        (
            "WW1 performance budgets",
            [sys.executable, str(REPO_ROOT / "tools" / "ww1_perf" / "validate_perf_budgets.py")],
        ),
    ]

    failed = False
    results: List[Tuple[int, str, str]] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(checks)) as pool:
        futures = [pool.submit(run_command, cmd) for _label, cmd in checks]
        for future in futures:
            results.append(future.result())
    for (label, _cmd), (code, stdout, stderr) in zip(checks, results):
        if code != 0:
            _report_failure(label, code, stdout, stderr)
            failed = True
        elif stdout.strip():
            print(stdout.strip())

    if failed:
        print("FAIL static verification failed")
        return 1
    print("PASS All static checks passed")
    return 0


def _parallel_count(value: object, cap: int = 8) -> int:
    try:
        return test_shards.resolve_parallel(value, cap=cap)  # type: ignore[arg-type]
    except ValueError as exc:
        print(f"FAIL {exc}")
        return -1


def _changed_plan(base: Optional[str]) -> Tuple[List[str], test_impact.ImpactPlan]:
    changed = test_impact.git_changed_paths(REPO_ROOT, base)
    return changed, test_impact.plan_impact(changed, REPO_ROOT)


def _pytest_flags(quiet: bool, fail_fast: bool) -> List[str]:
    # pytest.ini addopts already supplies one -q; passing -q again would turn
    # pytest into -qq (suppressing the summary counts line).
    flags = ["--tb=short"]
    if not quiet:
        flags.append("-v")
    if fail_fast:
        flags.append("-x")
    return flags


def _resolve_pytest_targets(
    paths: Sequence[str],
    changed: bool,
    base: Optional[str],
) -> Tuple[List[str], bool]:
    if paths:
        return list(paths), True
    if changed:
        changed_paths, plan = _changed_plan(base)
        if not changed_paths:
            print("No changed paths detected; no Python tests impacted.")
            return [], True
        if plan.python_full:
            print("Impact: full Python suite (unmapped/shared change)")
            return list(DEFAULT_PYTEST_TARGETS), True
        if not plan.python_paths:
            print(f"No Python tests impacted by {len(changed_paths)} changed path(s).")
            return [], True
        print(f"Impact: {len(plan.python_paths)} Python test file(s) selected")
        return list(plan.python_paths), True
    return list(DEFAULT_PYTEST_TARGETS), True


def _run_parallel_subprocesses(
    commands: Sequence[List[str]],
    envs: Sequence[Optional[Dict[str, str]]],
    timeout: int = 1800,
    max_workers: Optional[int] = None,
) -> List[Dict[str, object]]:
    results: List[Dict[str, object]] = [{} for _ in commands]

    def _run_one(index: int, cmd: List[str], env: Optional[Dict[str, str]]) -> Dict[str, object]:
        start = time.monotonic()
        try:
            proc = subprocess.run(
                cmd,
                cwd=REPO_ROOT,
                capture_output=True,
                text=True,
                timeout=timeout,
                env=env,
            )
            return {
                "index": index,
                "exit_code": proc.returncode,
                "stdout": proc.stdout or "",
                "stderr": proc.stderr or "",
                "elapsed": time.monotonic() - start,
            }
        except subprocess.TimeoutExpired:
            return {
                "index": index,
                "exit_code": -1,
                "stdout": "",
                "stderr": f"Command timed out after {timeout}s: {' '.join(cmd)}",
                "elapsed": time.monotonic() - start,
            }
        except Exception as exc:
            return {
                "index": index,
                "exit_code": -1,
                "stdout": "",
                "stderr": str(exc),
                "elapsed": time.monotonic() - start,
            }

    worker_count = max(1, int(max_workers) if max_workers else len(commands))
    with concurrent.futures.ThreadPoolExecutor(max_workers=worker_count) as pool:
        futures = [
            pool.submit(_run_one, index, cmd, env)
            for index, (cmd, env) in enumerate(zip(commands, envs))
        ]
        for future in concurrent.futures.as_completed(futures):
            result = future.result()
            results[int(result["index"])] = result
    return results


_PYTEST_COUNT_RE = re.compile(
    r"(\d+)\s+(passed|failed|skipped|errors?|xfailed|xpassed|deselected)"
)


def _pytest_summary_line(stdout: str) -> str:
    lines = [line.strip() for line in stdout.splitlines() if line.strip()]
    for line in reversed(lines):
        if "passed" in line or "failed" in line or "error" in line or "no tests ran" in line:
            return line.strip("= ").strip()
    return lines[-1] if lines else "no output"


def _pytest_counts(output: str) -> Dict[str, int]:
    counts = {"passed": 0, "failed": 0, "skipped": 0, "errors": 0}
    for line in output.splitlines():
        if " in " not in line and "no tests ran" not in line:
            continue
        for amount, kind in _PYTEST_COUNT_RE.findall(line):
            value = int(amount)
            if kind.startswith("error"):
                counts["errors"] += value
            elif kind in counts:
                counts[kind] += value
    return counts


def _pytest_command(items: Sequence[str], flags: Sequence[str]) -> List[str]:
    return [sys.executable, "-m", "pytest", *items, *flags]


def _run_pytest_parallel(
    items: Sequence[str],
    parallel: int,
    flags: List[str],
) -> int:
    weights = {item: test_shards.pytest_item_weight(REPO_ROOT, item) for item in items}
    ordered = sorted(items, key=lambda item: (-weights[item], item))
    commands = [_pytest_command([item], flags) for item in ordered]
    start = time.monotonic()
    results = _run_parallel_subprocesses(
        commands,
        [None] * len(commands),
        max_workers=min(parallel, len(commands)),
    )
    elapsed = time.monotonic() - start
    failed = False
    totals = {"passed": 0, "failed": 0, "skipped": 0, "errors": 0}
    for item, result in zip(ordered, results):
        code = int(result["exit_code"])
        stdout = str(result["stdout"])
        stderr = str(result["stderr"])
        output = stdout + "\n" + stderr
        counts = _pytest_counts(output)
        for key, value in counts.items():
            totals[key] += value
        if code != 0:
            failed = True
            print(f"FAIL pytest task {item} (exit {code})")
            if output.strip():
                print(_failure_excerpt(output))
    if failed:
        print(
            f"FAIL python tests: {totals['passed']} passed, {totals['skipped']} skipped, "
            f"{totals['failed']} failed, {totals['errors']} error(s) in {elapsed:.1f}s"
        )
        return 1
    print(
        f"PASS python tests: {totals['passed']} passed, {totals['skipped']} skipped "
        f"in {elapsed:.1f}s ({len(commands)} tasks, {min(parallel, len(commands))} workers)"
    )
    return 0


def test(
    paths: Optional[Sequence[str]] = None,
    *,
    changed: bool = False,
    base: Optional[str] = None,
    parallel: object = "auto",
    fail_fast: bool = False,
    quiet: bool = False,
) -> int:
    """Run pytest on the given paths (defaults to unit + integration suites)."""
    targets, _active = _resolve_pytest_targets(list(paths or []), changed, base)
    if not targets:
        return 0
    workers = _parallel_count(parallel, cap=8)
    if workers < 0:
        return 2
    flags = _pytest_flags(quiet=quiet, fail_fast=fail_fast)
    items = test_shards.discover_pytest_items(REPO_ROOT, targets)
    if not items:
        print("No Python tests matched.")
        return 1
    if workers <= 1 or len(items) <= 1:
        return run_command([sys.executable, "-m", "pytest", *targets, *flags], capture=False)[0]
    return _run_pytest_parallel(items, workers, flags)


def _coverage_tasks(
    items: Sequence[str],
    parallel: int,
    data_dir: Path,
) -> List[Tuple[Optional[str], List[str]]]:
    data_file = data_dir / ".coverage"
    groups: List[Tuple[Optional[str], Sequence[str]]]
    if parallel <= 1:
        groups = [(None, list(items))]
    else:
        weights = {item: test_shards.pytest_item_weight(REPO_ROOT, item) for item in items}
        ordered = sorted(items, key=lambda item: (-weights[item], item))
        groups = [(item, [item]) for item in ordered]
    tasks: List[Tuple[Optional[str], List[str]]] = []
    for label, group in groups:
        tasks.append(
            (
                label,
                [
                    sys.executable,
                    "-m",
                    "coverage",
                    "run",
                    "--rcfile",
                    str(COVERAGERC),
                    "--data-file",
                    str(data_file),
                    "--parallel-mode",
                    "-m",
                    "pytest",
                    *group,
                    "-q",
                ],
            )
        )
    return tasks


def _coverage_commands(
    items: Sequence[str],
    parallel: int,
    data_dir: Path,
) -> List[List[str]]:
    return [command for _label, command in _coverage_tasks(items, parallel, data_dir)]


def _parallel_coverage_tasks(
    items: Sequence[str],
    data_file: Path,
) -> List[Tuple[str, str, List[str]]]:
    weights = {item: test_shards.pytest_item_weight(REPO_ROOT, item) for item in items}
    ordered = sorted(items, key=lambda item: (-weights[item], item))
    tasks: List[Tuple[str, str, List[str]]] = []
    for item in ordered:
        if test_shards.item_touches_game_source(REPO_ROOT, item):
            command = [
                sys.executable,
                "-m",
                "coverage",
                "run",
                "--rcfile",
                str(COVERAGERC),
                "--data-file",
                str(data_file),
                "--parallel-mode",
                "-m",
                "pytest",
                item,
                "-q",
            ]
            tasks.append(("coverage", item, command))
        else:
            command = [sys.executable, "-m", "pytest", item, "-q"]
            tasks.append(("plain", item, command))
    return tasks


def coverage(parallel: object = "auto") -> int:
    """Run unit/integration tests under branch coverage and enforce the threshold."""
    workers = _parallel_count(parallel, cap=8)
    if workers < 0:
        return 2
    items = test_shards.discover_pytest_items(REPO_ROOT, DEFAULT_PYTEST_TARGETS)
    temp_dir = Path(tempfile.mkdtemp(prefix="janus-coverage-"))
    try:
        data_file = temp_dir / ".coverage"
        if workers <= 1 or len(items) <= 1:
            command = [
                sys.executable,
                "-m",
                "coverage",
                "run",
                "--rcfile",
                str(COVERAGERC),
                "--data-file",
                str(data_file),
                "--parallel-mode",
                "-m",
                "pytest",
                *items,
                "-q",
            ]
            code, stdout, stderr = run_command(command, capture=False)
            test_results = [{"exit_code": code, "stdout": stdout, "stderr": stderr, "elapsed": 0.0}]
            labels = [("coverage", "all tests")]
        else:
            parallel_tasks = _parallel_coverage_tasks(items, data_file)
            commands = [command for _kind, _label, command in parallel_tasks]
            coverage_count = sum(1 for kind, _label, _command in parallel_tasks if kind == "coverage")
            plain_count = len(parallel_tasks) - coverage_count
            print(
                f"Running {len(parallel_tasks)} Python test tasks "
                f"({coverage_count} coverage, {plain_count} tools-only not tracing game/src) "
                f"across {min(workers, len(parallel_tasks))} workers..."
            )
            test_results = _run_parallel_subprocesses(
                commands,
                [None] * len(commands),
                max_workers=min(workers, len(commands)),
            )
            labels = [(kind, label) for kind, label, _command in parallel_tasks]
        if len(test_results) > 1:
            for (kind, label), result in zip(labels, test_results):
                code = int(result["exit_code"])
                if code != 0:
                    print(f"FAIL coverage {kind} task {label} (exit {code})")
                    combined = "\n".join(
                        part for part in (str(result["stdout"]), str(result["stderr"])) if part
                    )
                    if combined:
                        print(_failure_excerpt(combined))
        first_code = next((int(result["exit_code"]) for result in test_results if int(result["exit_code"]) != 0), 0)
        if first_code != 0:
            print(f"FAIL coverage test run (exit {first_code})")
            return first_code

        combine_code, stdout, stderr = run_command(
            [
                sys.executable,
                "-m",
                "coverage",
                "combine",
                "--rcfile",
                str(COVERAGERC),
                "--data-file",
                str(data_file),
                str(temp_dir),
            ],
            capture=False,
        )
        if combine_code != 0:
            print(f"FAIL coverage combine (exit {combine_code})")
            return combine_code

        report_code, _, _ = run_command(
            [
                sys.executable,
                "-m",
                "coverage",
                "report",
                "--rcfile",
                str(COVERAGERC),
                "--data-file",
                str(data_file),
            ],
            capture=False,
        )
        if report_code != 0:
            print(f"FAIL coverage threshold not met (exit {report_code})")
            return report_code

        print("PASS coverage gate")
        return 0
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)


def run_harness() -> int:
    """Run the deterministic in-process multiplayer harness (all scenarios)."""
    code, _, _ = run_command([sys.executable, str(HARNESS)], capture=False)
    return code


def multi_clients(clients: Optional[int], scenarios: List[str]) -> int:
    """Run deterministic multiplayer scenarios through the test harness."""
    cmd = [sys.executable, str(HARNESS)]
    for scenario in scenarios:
        cmd.extend(["--scenario", scenario])
    if clients is not None:
        cmd.extend(["--clients", str(clients)])
    code, _, _ = run_command(cmd, capture=False)
    return code


def _resolve_godot_bin(explicit: Optional[str]) -> Optional[str]:
    """Resolve the Godot 4.8 binary path.

    Discovery order:
    1. Explicit --godot argument
    2. GODOT_BIN environment variable
    3. Local repo paths (tools/godot/4.8/)
    4. PATH (godot, godot4, godot4.8)
    """
    if explicit:
        return explicit
    env = os.environ.get("GODOT_BIN")
    if env:
        return env

    # Check local repo paths (matching launch.ps1 discovery)
    repo_root = Path(__file__).resolve().parent.parent
    local_candidates = [
        repo_root / "tools" / "godot" / "4.8" / "Godot_v4.8-stable_win64.exe",
        repo_root / "tools" / "godot" / "4.8" / "Godot_v4.8-stable_win64_console.exe",
    ]
    for candidate in local_candidates:
        if candidate.exists():
            return str(candidate)

    # Check PATH
    for name in ("godot", "godot4", "godot4.8"):
        found = shutil.which(name)
        if found:
            return found
    return None


def _godot_command(
    resolved: str,
    files: Optional[Sequence[str]],
    filter_text: str,
    timings_path: Optional[Path],
    allow_empty: bool,
) -> List[str]:
    cmd = [
        resolved,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "res://tests/run_tests.gd",
        "--",
    ]
    if filter_text:
        cmd.extend(["--filter", filter_text])
    if files is not None:
        for res_path in files:
            cmd.extend(["--file", res_path])
    if timings_path is not None:
        cmd.extend(["--timings-json", timings_path.as_posix()])
    if allow_empty:
        cmd.append("--allow-empty")
    return cmd


def _print_timings(merged: Dict[str, Dict[str, float]], limit: int) -> None:
    if limit <= 0:
        return
    files = sorted(merged.get("files", {}).items(), key=lambda item: (-item[1], item[0]))[:limit]
    tests = sorted(merged.get("tests", {}).items(), key=lambda item: (-item[1], item[0]))[:limit]
    if files:
        print(f"Slowest GDScript files (top {len(files)}):")
        for name, ms in files:
            print(f"  {ms / 1000.0:7.2f}s  {name}")
    if tests:
        print(f"Slowest GDScript tests (top {len(tests)}):")
        for name, ms in tests:
            print(f"  {ms / 1000.0:7.2f}s  {name}")


def _read_timings(paths: Sequence[Path]) -> Dict[str, Dict[str, float]]:
    payloads: List[Dict[str, object]] = []
    for path in paths:
        if path.is_file():
            try:
                import json

                payloads.append(json.loads(path.read_text(encoding="utf-8")))
            except Exception:
                continue
    return test_shards.merge_timings(payloads)


def godot_test(
    godot_bin: Optional[str] = None,
    *,
    filter_text: str = "",
    changed: bool = False,
    base: Optional[str] = None,
    parallel: object = "auto",
    timings: int = 0,
    verbose: bool = False,
    files: Optional[Sequence[str]] = None,
) -> int:
    """Run GDScript tests with the headless Godot test runner."""
    selected_files: Optional[List[str]] = None
    if files is not None:
        selected_files = list(files)
    elif changed:
        changed_paths, plan = _changed_plan(base)
        if not changed_paths:
            print("No changed paths detected; no GDScript tests impacted.")
            return 0
        if plan.godot_full:
            print("Impact: full GDScript suite (unmapped/shared change)")
            selected_files = None
        elif plan.godot_files:
            selected_files = ["res://" + path for path in plan.godot_files]
            print(f"Impact: {len(selected_files)} GDScript test file(s) selected")
        else:
            print(f"No GDScript tests impacted by {len(changed_paths)} changed path(s).")
            return 0
    else:
        selected_files = None

    if selected_files is None:
        discovered = test_shards.discover_godot_files(REPO_ROOT)
        selected_files = discovered
    if filter_text:
        matched = test_shards.godot_filtered_files(REPO_ROOT, selected_files, filter_text)
        if not matched:
            print(f"FAIL godot tests: no tests matched filter {filter_text!r}")
            return 1
        selected_files = matched
    if not selected_files:
        print("FAIL godot tests: no test files discovered")
        return 1

    resolved = _resolve_godot_bin(godot_bin)
    if not resolved:
        print("FAIL Godot executable not found. Set GODOT_BIN or pass --godot <path>.")
        return 1
    workers = _parallel_count(parallel, cap=4)
    if workers < 0:
        return 2

    temp_dir = Path(tempfile.mkdtemp(prefix="jg-"))
    try:
        ordered_files = sorted(selected_files)
        worker_count = min(workers, len(ordered_files)) if workers > 1 else 1
        if worker_count <= 1:
            timing_path = temp_dir / "t0.json"
            user_dir = temp_dir / "u0"
            user_dir.mkdir(parents=True, exist_ok=True)
            command = _godot_command(
                resolved,
                ordered_files,
                filter_text,
                timing_path,
                allow_empty=False,
            )
            env = test_shards.isolated_user_data_env(os.environ, user_dir)
            start = time.monotonic()
            results = _run_parallel_subprocesses(
                [command],
                [env],
                timeout=1800,
                max_workers=1,
            )
            elapsed = time.monotonic() - start
            aggregate = test_shards.aggregate_runner_results(results)
            result = results[0]
            code = int(result["exit_code"])
            stdout = str(result["stdout"])
            stderr = str(result["stderr"])
            failed = not bool(aggregate["ok"])
            if failed:
                print(f"FAIL godot tests (exit {code})")
                combined = "\n".join(part for part in (stdout, stderr) if part)
                if combined:
                    print(_failure_excerpt(combined))
            elif verbose and stdout:
                print(stdout, end="" if stdout.endswith("\n") else "\n")
            if timings:
                _print_timings(_read_timings([timing_path]), timings)
            if failed:
                print(
                    f"FAIL godot tests: {aggregate['passed']} passed, {aggregate['failed']} failed, "
                    f"{aggregate['files']} files, 1 worker in {elapsed:.1f}s"
                )
                if aggregate["missing_summary"]:
                    print(
                        "FAIL godot tests: missing SUMMARY from file task(s) "
                        f"{[ordered_files[idx] for idx in aggregate['missing_summary']]}"
                    )
                return 1
            print(
                f"PASS godot tests: {aggregate['passed']} passed, {aggregate['failed']} failed, "
                f"{aggregate['files']} files in {elapsed:.1f}s (single process)"
            )
            return 0

        print(
            f"Running {len(ordered_files)} GDScript test files across "
            f"{worker_count} dynamic worker(s)..."
        )
        timing_paths: List[Path] = [temp_dir / f"t{index}.json" for index in range(len(ordered_files))]
        commands: List[List[str]] = []
        envs: List[Dict[str, str]] = []
        for index, res_path in enumerate(ordered_files):
            user_dir = temp_dir / f"u{index}"
            user_dir.mkdir(parents=True, exist_ok=True)
            commands.append(
                _godot_command(
                    resolved,
                    [res_path],
                    filter_text,
                    timing_paths[index],
                    allow_empty=False,
                )
            )
            envs.append(test_shards.isolated_user_data_env(os.environ, user_dir))

        # Submit heaviest estimated files first so dynamic workers stay balanced;
        # results remain indexed by sorted file order for deterministic reporting.
        weights = [
            test_shards.godot_file_weight(REPO_ROOT, res_path) for res_path in ordered_files
        ]
        schedule = sorted(range(len(ordered_files)), key=lambda idx: (-weights[idx], ordered_files[idx]))
        scheduled_commands = [commands[idx] for idx in schedule]
        scheduled_envs = [envs[idx] for idx in schedule]
        start = time.monotonic()
        scheduled_results = _run_parallel_subprocesses(
            scheduled_commands,
            scheduled_envs,
            timeout=1800,
            max_workers=worker_count,
        )
        elapsed = time.monotonic() - start
        results: List[Dict[str, object]] = [{} for _ in ordered_files]
        for scheduled_index, original_index in enumerate(schedule):
            results[original_index] = scheduled_results[scheduled_index]

        aggregate = test_shards.aggregate_runner_results(results)
        failed = not bool(aggregate["ok"])
        for index, result in enumerate(results):
            code = int(result["exit_code"])
            stdout = str(result["stdout"])
            stderr = str(result["stderr"])
            summary = test_shards.runner_summary(stdout + "\n" + stderr)
            label = ordered_files[index]
            if code == 0 and summary is not None and summary["failed"] == 0:
                if verbose and stdout:
                    print(stdout, end="" if stdout.endswith("\n") else "\n")
            else:
                failed = True
                print(f"FAIL godot test {label} (exit {code})")
                combined = "\n".join(part for part in (stdout, stderr) if part)
                if combined:
                    print(_failure_excerpt(combined))

        if timings:
            _print_timings(_read_timings(timing_paths), timings)

        if failed:
            print(
                f"FAIL godot tests: {aggregate['passed']} passed, {aggregate['failed']} failed, "
                f"{aggregate['files']} files, {worker_count} worker(s) in {elapsed:.1f}s"
            )
            if aggregate["missing_summary"]:
                print(
                    "FAIL godot tests: missing SUMMARY from file task(s) "
                    f"{[ordered_files[idx] for idx in aggregate['missing_summary']]}"
                )
            return 1
        print(
            f"PASS godot tests: {aggregate['passed']} passed, {aggregate['failed']} failed, "
            f"{aggregate['files']} files in {elapsed:.1f}s ({worker_count} worker(s))"
        )
        return 0
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)


def net_smoke(godot_bin: Optional[str], launch: bool, auto: bool, mode: str = "lobby") -> int:
    """Print/launch a 2-instance local ENet smoke test (manual) or run automated headless smoke."""
    resolved = _resolve_godot_bin(godot_bin)
    if not resolved:
        print("FAIL Godot executable not found. Set GODOT_BIN or pass --godot <path>.")
        return 1

    base = Path(os.environ.get("TEMP", r"C:\Users\Andrew\AppData\Local\Temp")) / "janus-net-smoke"
    host_dir = base / "host"
    client_dir = base / "client"
    host_dir.mkdir(parents=True, exist_ok=True)
    client_dir.mkdir(parents=True, exist_ok=True)
    host_env = test_shards.isolated_user_data_env(os.environ, host_dir)
    client_env = test_shards.isolated_user_data_env(os.environ, client_dir)

    host_cmd = [resolved, "--path", str(REPO_ROOT)]
    client_cmd = [resolved, "--path", str(REPO_ROOT)]

    print("Janus 2-instance ENet smoke (manual)")
    print("1. Start HOST instance: Hub -> Multiplayer Lobby -> Host Session -> Toggle Lock-In")
    print("2. Start CLIENT instance: Hub -> Multiplayer Lobby -> Join Session (127.0.0.1) -> Toggle Lock-In")
    print("3. On HOST: Start Mission. Verify both load mission, positions sync, objective/enemy/fail/extract state stays consistent.")
    print("4. Verify disconnect: close host/client; other side should show session error / return safely.")
    print("")
    print("Host command (isolated local user-data env):")
    print(" ".join(host_cmd))
    print("Client command (isolated local user-data env):")
    print(" ".join(client_cmd))

    if auto:
        host_auto = [
            resolved,
            "--headless",
            "--path",
            str(REPO_ROOT),
            "--",
            "--net-smoke=host",
            "--net-smoke-port=7010",
            f"--net-smoke-mode={mode}",
        ]
        client_auto = [
            resolved,
            "--headless",
            "--path",
            str(REPO_ROOT),
            "--",
            "--net-smoke=client",
            "--net-smoke-port=7010",
            "--net-smoke-address=127.0.0.1",
            f"--net-smoke-mode={mode}",
        ]
        print("")
        print("Running automated headless net smoke...")
        host_out_path = base / "host.out.txt"
        host_err_path = base / "host.err.txt"
        client_out_path = base / "client.out.txt"
        client_err_path = base / "client.err.txt"
        for p in (host_out_path, host_err_path, client_out_path, client_err_path):
            p.write_text("", encoding="utf-8")
        with host_out_path.open("w", encoding="utf-8") as ho, host_err_path.open("w", encoding="utf-8") as he:
            host_proc = subprocess.Popen(
                host_auto,
                cwd=str(REPO_ROOT),
                stdout=ho,
                stderr=he,
                text=True,
                env=host_env,
            )
            # small delay so host listens
            time.sleep(1.0)
            with client_out_path.open("w", encoding="utf-8") as co, client_err_path.open("w", encoding="utf-8") as ce:
                client_proc = subprocess.Popen(
                    client_auto,
                    cwd=str(REPO_ROOT),
                    stdout=co,
                    stderr=ce,
                    text=True,
                    env=client_env,
                )
                try:
                    client_code = client_proc.wait(timeout=45)
                except subprocess.TimeoutExpired:
                    client_proc.kill()
                    client_code = client_proc.wait(timeout=5)
            try:
                host_code = host_proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                host_proc.kill()
                host_code = host_proc.wait(timeout=5)

        host_out = host_out_path.read_text(encoding="utf-8", errors="replace")
        host_err = host_err_path.read_text(encoding="utf-8", errors="replace")
        client_out = client_out_path.read_text(encoding="utf-8", errors="replace")
        client_err = client_err_path.read_text(encoding="utf-8", errors="replace")
        host_text = host_out + "\n" + host_err
        client_text = client_out + "\n" + client_err
        print("--- host output (tail) ---")
        print("\n".join(host_text.splitlines()[-20:]))
        print("--- client output (tail) ---")
        print("\n".join(client_text.splitlines()[-20:]))
        passed = host_code == 0 and client_code == 0 and "NET_SMOKE PASS" in host_text and "NET_SMOKE PASS" in client_text
        if passed and mode == "mission":
            passed = "NET_SMOKE mission_result=completed" in host_text and "NET_SMOKE mission_result=completed" in client_text
        if passed:
            print("PASS net smoke")
            return 0
        print(f"FAIL net smoke (host={host_code} client={client_code})")
        return 1

    if not launch:
        return 0

    subprocess.Popen(host_cmd, cwd=str(REPO_ROOT), env=host_env)
    subprocess.Popen(client_cmd, cwd=str(REPO_ROOT), env=client_env)
    print("PASS launched 2 Godot instances")
    return 0


def impact_command(
    paths: Optional[Sequence[str]] = None,
    *,
    base: Optional[str] = None,
    json_output: bool = False,
) -> int:
    """Explain which scoped tests apply to changed or explicitly given paths."""
    if paths:
        changed = [str(path) for path in paths]
    else:
        changed = test_impact.git_changed_paths(REPO_ROOT, base)
    plan = test_impact.plan_impact(changed, REPO_ROOT)
    if json_output:
        print(test_impact.plan_json(plan, changed))
    else:
        print(test_impact.format_plan(plan, changed))
    return 0


def quick(
    paths: Optional[Sequence[str]] = None,
    *,
    base: Optional[str] = None,
    parallel: object = "auto",
    godot_bin: Optional[str] = None,
    skip_godot: bool = False,
    verbose: bool = False,
    timings: int = 0,
) -> int:
    """Run static verify plus scoped Python/GDScript/harness checks for changed paths."""
    changed = [str(path) for path in paths] if paths else test_impact.git_changed_paths(REPO_ROOT, base)
    plan = test_impact.plan_impact(changed, REPO_ROOT)
    print(f"Quick check: {len(changed)} changed path(s)")
    if changed:
        print(test_impact.format_plan(plan, changed))
    steps: List[Tuple[str, int, float]] = []

    verify_start = time.monotonic()
    verify_code = verify()
    steps.append(("static verify", verify_code, time.monotonic() - verify_start))
    if verify_code != 0:
        print("FAIL quick (static verify failed)")
        return verify_code

    python_targets: Optional[List[str]] = None
    if plan.python_full:
        python_targets = list(DEFAULT_PYTEST_TARGETS)
    elif plan.python_paths:
        python_targets = list(plan.python_paths)
    if python_targets:
        start = time.monotonic()
        code = test(
            python_targets,
            parallel=parallel,
            quiet=False,
            fail_fast=False,
        )
        steps.append(("python tests", code, time.monotonic() - start))

    godot_needed = plan.godot_full or bool(plan.godot_files)
    resolved_godot = _resolve_godot_bin(godot_bin)
    if godot_needed and not skip_godot and resolved_godot:
        start = time.monotonic()
        if plan.godot_full:
            code = godot_test(
                resolved_godot,
                parallel=parallel,
                verbose=verbose,
                timings=timings,
            )
        else:
            code = godot_test(
                resolved_godot,
                parallel=parallel,
                verbose=verbose,
                timings=timings,
                files=["res://" + path for path in plan.godot_files],
            )
        steps.append(("godot tests", code, time.monotonic() - start))
    elif godot_needed:
        reason = "--skip-godot" if skip_godot else "Godot executable not found"
        print(f"SKIP godot tests: {reason}")
        steps.append(("godot tests", -2, 0.0))

    if plan.harness:
        start = time.monotonic()
        code = run_harness()
        steps.append(("multiplayer harness", code, time.monotonic() - start))

    if plan.net_smoke:
        if skip_godot or not resolved_godot:
            print("SKIP net smoke: Godot executable unavailable or --skip-godot")
            steps.append(("net smoke", -2, 0.0))
        else:
            for mode in ("lobby", "mission"):
                start = time.monotonic()
                code = net_smoke(resolved_godot, False, True, mode)
                steps.append((f"net smoke {mode}", code, time.monotonic() - start))

    failed = any(status not in (0, -2) for _name, status, _seconds in steps)
    print("Quick summary:")
    for name, status, seconds in steps:
        label = "PASS" if status == 0 else ("SKIP" if status == -2 else "FAIL")
        print(f"  {label}: {name} ({seconds:.2f}s)")
    if failed:
        print("FAIL quick")
        return 1
    print("PASS quick")
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Janus Development CLI")
    parser.add_argument(
        "command",
        choices=["verify", "test", "coverage", "godot-test", "net-smoke", "multi", "test-multiplayer", "impact", "quick"],
        help="Command to run",
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Optional pytest paths for 'test'; explicit changed paths for 'impact'/'quick'",
    )
    parser.add_argument(
        "--clients",
        type=int,
        default=2,
        help="Number of clients for multiplayer test",
    )
    parser.add_argument(
        "--scenario",
        action="append",
        default=[],
        help="Specific multiplayer scenario ID (repeatable)",
    )
    parser.add_argument(
        "--godot",
        default=None,
        help="Path to Godot executable for 'godot-test'/'net-smoke'/'quick' (or set GODOT_BIN)",
    )
    parser.add_argument(
        "--launch",
        action="store_true",
        help="For net-smoke: launch two Godot instances",
    )
    parser.add_argument(
        "--auto",
        action="store_true",
        help="For net-smoke: run automated headless host/client smoke and wait for PASS",
    )
    parser.add_argument(
        "--mode",
        default="lobby",
        choices=["lobby", "mission"],
        help="For net-smoke --auto: connect/start smoke or mission-flow smoke",
    )
    parser.add_argument(
        "--changed",
        action="store_true",
        help="For test/godot-test: select affected tests from git diff against --base",
    )
    parser.add_argument(
        "--base",
        default=None,
        help="Git base ref for --changed/impact/quick (default: merge-base with origin/main or main)",
    )
    parser.add_argument(
        "--parallel",
        default="auto",
        help="Worker count for test/coverage/godot-test/quick: positive integer or 'auto'",
    )
    parser.add_argument(
        "--filter",
        default="",
        help="For godot-test: runner display-name substring filter",
    )
    parser.add_argument(
        "--timings",
        nargs="?",
        const=10,
        default=0,
        type=int,
        help="For godot-test/quick: print the N slowest GDScript files/tests (default 10)",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="For godot-test/quick: print passing shard output",
    )
    parser.add_argument(
        "--fail-fast",
        action="store_true",
        help="For test: stop each pytest shard on first failure",
    )
    parser.add_argument(
        "--quiet",
        action="store_true",
        help="For test: quieter pytest output",
    )
    parser.add_argument(
        "--skip-godot",
        action="store_true",
        help="For quick: skip impacted Godot/ENet checks",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="For impact: print JSON plan",
    )

    args = parser.parse_args(argv)

    if args.command == "verify":
        return verify()
    if args.command == "test":
        return test(
            args.paths,
            changed=args.changed,
            base=args.base,
            parallel=args.parallel,
            fail_fast=args.fail_fast,
            quiet=args.quiet,
        )
    if args.command == "coverage":
        return coverage(parallel=args.parallel)
    if args.command == "godot-test":
        return godot_test(
            args.godot,
            filter_text=args.filter,
            changed=args.changed,
            base=args.base,
            parallel=args.parallel,
            timings=args.timings,
            verbose=args.verbose,
        )
    if args.command == "net-smoke":
        return net_smoke(args.godot, args.launch, args.auto, args.mode)
    if args.command == "impact":
        return impact_command(args.paths, base=args.base, json_output=args.json)
    if args.command == "quick":
        return quick(
            args.paths or None,
            base=args.base,
            parallel=args.parallel,
            godot_bin=args.godot,
            skip_godot=args.skip_godot,
            verbose=args.verbose,
            timings=args.timings,
        )
    return multi_clients(args.clients, args.scenario)


if __name__ == "__main__":
    sys.exit(main())
