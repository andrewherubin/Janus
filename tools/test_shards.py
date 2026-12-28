"""Pure helpers for sharded test execution, timing aggregation and isolation."""

from __future__ import annotations

import ast
import os
import re
from pathlib import Path
from typing import Dict, List, Mapping, Optional, Sequence, Set, Tuple, Union

GODOT_TEST_DIRS: Tuple[str, ...] = (
    "tests/unit",
    "tests/integration",
    "tests/regression",
    "tests/e2e",
)
PYTEST_ROOTS: Tuple[str, ...] = ("game/tests/unit", "game/tests/integration")

SUMMARY_RE = re.compile(r"SUMMARY passed=(\d+) failed=(\d+) total=(\d+) files=(\d+)")
PYTEST_DEF_RE = re.compile(r"(?m)^\s*def\s+(test_[A-Za-z0-9_]*)\s*\(")
GODOT_METHOD_RE = re.compile(r"(?m)^\s*func\s+(test_[A-Za-z0-9_]*)\s*\(")
PYTEST_HEAVY_MARKERS: Tuple[str, ...] = (
    "render_assets(",
    "render_audio(",
    "build_all(",
    "build_kit_layout(",
    "build_registry(",
    "verify_static(",
    "subprocess.run(",
)
GODOT_HEAVY_MARKERS: Tuple[str, ...] = (
    "_build_world(",
    "_mission_world(",
    "_new_mission(",
    "MissionScript.new(",
    "mission.tscn",
    "WorldAssetLibraryScript.",
)


def auto_worker_count(cap: int = 8) -> int:
    """Return a bounded default worker count for the current machine."""
    detected = os.cpu_count() or 1
    return max(1, min(int(detected), int(cap)))


def resolve_parallel(value: Union[int, str, None], cap: int = 8) -> int:
    """Parse an ``--parallel`` value: positive int or ``auto`` (or None)."""
    if value is None:
        return 1
    if isinstance(value, bool):
        raise ValueError("parallel worker count must be a positive integer or 'auto'")
    if isinstance(value, int):
        if value < 1:
            raise ValueError("parallel worker count must be >= 1")
        return value
    text = str(value).strip().lower()
    if text == "auto":
        return auto_worker_count(cap)
    try:
        parsed = int(text)
    except ValueError as exc:
        raise ValueError(f"invalid parallel worker count: {value!r}") from exc
    if parsed < 1:
        raise ValueError("parallel worker count must be >= 1")
    return parsed


def discover_pytest_items(repo_root: Path, targets: Sequence[str]) -> List[str]:
    """Expand pytest target directories into sorted test files/node ids."""
    root = Path(repo_root)
    items: List[str] = []
    seen = set()
    for raw in targets:
        target = str(raw).replace("\\", "/")
        node_parts = target.split("::", 1)
        file_part = node_parts[0]
        candidate = root / file_part
        if len(node_parts) == 1 and candidate.is_dir():
            discovered = sorted(
                path.relative_to(root).as_posix()
                for path in candidate.rglob("test_*.py")
                if path.is_file()
            )
            expanded = discovered
        else:
            expanded = [target]
        for item in expanded:
            if item not in seen:
                seen.add(item)
                items.append(item)
    return sorted(items)


def pytest_item_weight(repo_root: Path, item: str) -> int:
    """Deterministic rough cost estimate for a pytest file or node id."""
    file_part = item.split("::", 1)[0]
    path = Path(repo_root) / file_part
    if not path.is_file():
        return 1
    text = path.read_text(encoding="utf-8", errors="replace")
    tests = len(PYTEST_DEF_RE.findall(text))
    size_kb = max(1, path.stat().st_size // 1024)
    heavy = sum(text.count(marker) for marker in PYTEST_HEAVY_MARKERS)
    return max(1, tests * 10 + size_kb + heavy * 40)


def plan_shards(
    items: Sequence[str],
    count: int,
    weights: Optional[Mapping[str, int]] = None,
) -> List[List[str]]:
    """Greedily balance items across at most ``count`` deterministic shards."""
    if count < 1:
        raise ValueError("shard count must be >= 1")
    ordered = sorted(items)
    if not ordered:
        return []
    effective = min(int(count), len(ordered))
    weight_map = weights or {}
    ranked = sorted(
        ordered,
        key=lambda item: (-max(1, int(weight_map.get(item, 1))), item),
    )
    buckets: List[List[str]] = [[] for _ in range(effective)]
    loads = [0] * effective
    for item in ranked:
        target = min(range(effective), key=lambda index: (loads[index], index))
        buckets[target].append(item)
        loads[target] += max(1, int(weight_map.get(item, 1)))
    planned: List[List[str]] = []
    for bucket in buckets:
        if bucket:
            planned.append(sorted(bucket))
    return planned


def discover_godot_files(
    repo_root: Path,
    dirs: Sequence[str] = GODOT_TEST_DIRS,
) -> List[str]:
    """Discover Godot test scripts as sorted ``res://`` paths."""
    root = Path(repo_root)
    found = set()
    for raw in dirs:
        rel = str(raw).replace("\\", "/")
        if rel.startswith("res://"):
            rel = rel[len("res://"):]
        base = root / rel
        if not base.is_dir():
            continue
        for path in base.rglob("*_test.gd"):
            if path.is_file():
                found.add("res://" + path.relative_to(root).as_posix())
    return sorted(found)


def godot_filtered_files(
    repo_root: Path,
    files: Sequence[str],
    filter_text: str,
) -> List[str]:
    """Return files containing at least one test whose display name matches."""
    if not filter_text:
        return sorted(files)
    needle = filter_text.lower()
    root = Path(repo_root)
    selected: List[str] = []
    for res_path in sorted(files):
        rel = res_path[len("res://"):] if res_path.startswith("res://") else res_path
        path = root / rel
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for method in GODOT_METHOD_RE.findall(text):
            if needle in f"{res_path}::{method}".lower():
                selected.append(res_path)
                break
    return selected


def godot_file_weight(repo_root: Path, res_path: str) -> int:
    """Deterministic rough cost estimate for a Godot test script."""
    rel = res_path[len("res://"):] if res_path.startswith("res://") else res_path
    path = Path(repo_root) / rel
    if not path.is_file():
        return 1
    text = path.read_text(encoding="utf-8", errors="replace")
    tests = len(GODOT_METHOD_RE.findall(text))
    size_kb = max(1, path.stat().st_size // 1024)
    heavy = sum(text.count(marker) for marker in GODOT_HEAVY_MARKERS)
    return max(1, tests * 10 + size_kb + heavy * 40)


def plan_godot_shards(
    repo_root: Path,
    files: Sequence[str],
    count: int,
    weights: Optional[Mapping[str, int]] = None,
) -> List[List[str]]:
    """Balance Godot test scripts across shards using deterministic weights."""
    weight_map: Dict[str, int] = dict(weights or {})
    for res_path in files:
        weight_map.setdefault(res_path, godot_file_weight(repo_root, res_path))
    return plan_shards(list(files), count, weight_map)


def runner_summary(text: str) -> Optional[Dict[str, int]]:
    """Parse the last SUMMARY line printed by the Godot test runner."""
    matches = SUMMARY_RE.findall(text)
    if not matches:
        return None
    passed, failed, total, files = (int(part) for part in matches[-1])
    return {"passed": passed, "failed": failed, "total": total, "files": files}


def merge_timings(entries: Sequence[Mapping[str, object]]) -> Dict[str, Dict[str, float]]:
    """Merge per-shard timings JSON payloads into one dictionary."""
    merged: Dict[str, Dict[str, float]] = {"files": {}, "tests": {}}
    for payload in entries:
        if not isinstance(payload, Mapping):
            continue
        for key in ("files", "tests"):
            section = payload.get(key)
            if not isinstance(section, Mapping):
                continue
            target = merged[key]
            for name, value in section.items():
                try:
                    numeric = float(value)
                except (TypeError, ValueError):
                    continue
                target[str(name)] = target.get(str(name), 0.0) + numeric
    return merged


def aggregate_runner_results(
    results: Sequence[Mapping[str, object]],
) -> Dict[str, object]:
    """Aggregate shard results and require every shard to report a summary."""
    passed = 0
    failed = 0
    total = 0
    files = 0
    missing: List[int] = []
    exit_codes: List[int] = []
    ok = True
    for index, result in enumerate(results):
        exit_code = int(result.get("exit_code", 1))
        exit_codes.append(exit_code)
        stdout = str(result.get("stdout", ""))
        stderr = str(result.get("stderr", ""))
        summary = runner_summary(stdout + "\n" + stderr)
        if summary is None:
            missing.append(index)
            ok = False
            continue
        passed += summary["passed"]
        failed += summary["failed"]
        total += summary["total"]
        files += summary["files"]
        if exit_code != 0 or summary["failed"] > 0:
            ok = False
    if not results:
        ok = False
    if total <= 0:
        ok = False
    return {
        "passed": passed,
        "failed": failed,
        "total": total,
        "files": files,
        "shards": len(results),
        "exit_codes": exit_codes,
        "missing_summary": missing,
        "ok": ok,
    }


_GAME_SOURCE_MARKERS = re.compile(
    r"game/src|\bGAME_SRC\b|\bSRC_DIR\b|"
    r"^\s*(?:from|import)\s+(?:content|core|platform_services|app|net)\b",
    re.MULTILINE,
)
_SOURCE_IMPORT_ROOTS = {"content", "core", "platform_services", "app", "net"}


def item_touches_game_source(repo_root: Path, item: str) -> bool:
    """Best-effort static check whether a pytest item can measure ``game/src``.

    Used only to skip coverage *tracing* (not execution) for heavy tools tests
    that never import production modules. Unknown/parse-failure cases are
    treated as touching source so coverage measurement stays conservative.
    """
    root = Path(repo_root)
    relative = item.split("::", 1)[0]
    test_path = root / relative
    if not test_path.is_file():
        return True
    tools_dir = root / "tools"
    tool_files: Dict[str, Path] = {}
    if tools_dir.is_dir():
        for path in tools_dir.rglob("*.py"):
            tool_files[path.stem] = path
            rel = path.relative_to(tools_dir).with_suffix("")
            tool_files[".".join(rel.parts)] = path

    checked: Set[Path] = set()
    pending: List[Path] = [test_path]

    def _markers(path: Path) -> Optional[Set[str]]:
        try:
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        except (OSError, SyntaxError):
            return None
        names: Set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    names.add(alias.name)
            elif isinstance(node, ast.ImportFrom) and node.module:
                names.add(node.module)
        return names

    while pending:
        path = pending.pop()
        if path in checked:
            continue
        checked.add(path)
        try:
            text = path.read_text(encoding="utf-8")
        except OSError:
            return True
        if _GAME_SOURCE_MARKERS.search(text):
            return True
        imported_names = _markers(path)
        if imported_names is None:
            return True
        for imported in imported_names:
            root_module = imported.split(".", 1)[0]
            if root_module in _SOURCE_IMPORT_ROOTS:
                return True
            candidate = tool_files.get(imported) or tool_files.get(root_module)
            if candidate is not None and candidate not in checked:
                pending.append(candidate)
    return False


def isolated_user_data_env(
    base_env: Mapping[str, str],
    user_dir: Path,
    platform_name: Optional[str] = None,
) -> Dict[str, str]:
    """Return a child-process env that redirects Godot ``user://`` to ``user_dir``."""
    env = dict(base_env)
    target = str(Path(user_dir).resolve())
    # Hit every Godot user-data root so isolation works regardless of platform.
    env["APPDATA"] = target
    env["XDG_DATA_HOME"] = target
    env["HOME"] = target
    return env
