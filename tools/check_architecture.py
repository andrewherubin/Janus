"""Repository structure and quality guardrails.

Fails on code that is not real, runnable code: Markdown masquerading as source,
pass-only production functions, invalid content JSON, disallowed imports, and
missing context files.
"""

from __future__ import annotations

import ast
import json
import sys
from pathlib import Path
from typing import Dict, List, Set

REPO_ROOT = Path(__file__).resolve().parents[1]

# Layer -> internal packages it may import (stdlib is always allowed).
LAYER_ALLOWED_IMPORTS: Dict[str, Set[str]] = {
    "core": {"core"},
    "content": set(),
    "platform_services": set(),
    "net": {"core"},
    "app": {"core", "content", "net", "platform_services"},
}
LOCAL_PACKAGES = set(LAYER_ALLOWED_IMPORTS)

REQUIRED_CONTEXT_FILES = [
    "README.md",
    "CONTRIBUTING.md",
    "AGENTS.md",
    "docs/ARCHITECTURE.md",
    "docs/context/AGENTS.md",
    "docs/context/CHANGE_MAP.md",
    "docs/context/COMMANDS.md",
    "docs/context/CURRENT_STATE.md",
    "docs/context/INVARIANTS.md",
    "docs/context/STATE_OWNERSHIP.md",
    "docs/design/NEXT_ERA_CARRYOVER.md",
    "docs/design/WW1_QUALITY_STANDARDS.md",
    "docs/design/WW1_VERTICAL_SLICE.md",
    "docs/design/ww1_standards.json",
    "docs/design/MULTI_ERA_ARCHITECTURE.md",
    "docs/design/MULTI_ERA_DROP_IN_GUIDE.md",
    "docs/design/MERCENARY_AND_SECTION_WORK.md",
    "docs/design/PLAYTEST_ROADMAP.md",
    "docs/spikes/README.md",
]

REQUIRED_CONFIG_FILES = [
    ".coveragerc",
    "tools/requirements.txt",
]

MARKDOWN_MARKERS = ("`" * 3, "**Status" + ":**")


def _is_stdlib(module: str) -> bool:
    return module in sys.stdlib_module_names or module == "__future__"


def _strip_docstring(body: List[ast.stmt]) -> List[ast.stmt]:
    if (
        body
        and isinstance(body[0], ast.Expr)
        and isinstance(body[0].value, ast.Constant)
        and isinstance(body[0].value.value, str)
    ):
        return body[1:]
    return body


def _is_placeholder_statement(stmt: ast.stmt) -> bool:
    if isinstance(stmt, ast.Pass):
        return True
    if isinstance(stmt, ast.Expr) and isinstance(stmt.value, ast.Constant):
        return stmt.value.value is Ellipsis
    if isinstance(stmt, ast.Raise) and stmt.exc is not None:
        exc = stmt.exc
        if isinstance(exc, ast.Name) and exc.id == "NotImplementedError":
            return True
        if isinstance(exc, ast.Call) and isinstance(exc.func, ast.Name):
            return exc.func.id == "NotImplementedError"
    return False


def detect_markdown_disguise(path: Path, text: str) -> List[str]:
    """Return errors if a source file contains Markdown document artifacts."""
    errors: List[str] = []
    for marker in MARKDOWN_MARKERS:
        if marker in text:
            errors.append(f"{path}: contains Markdown artifact {marker!r}")
    if path.suffix == ".gd":
        for line in text.splitlines():
            stripped = line.strip()
            if not stripped or stripped.startswith("#") or stripped.startswith("@"):
                continue
            if stripped.startswith(("extends ", "class_name ")):
                break
            errors.append(
                f"{path}: first GDScript statement should be extends/class_name/@annotation, "
                f"got {stripped[:60]!r}"
            )
            break
    return errors


def check_python_file(path: Path, relative: Path) -> List[str]:
    errors: List[str] = []
    text = path.read_text(encoding="utf-8")
    errors.extend(detect_markdown_disguise(relative, text))

    try:
        tree = ast.parse(text, filename=str(relative))
    except SyntaxError as exc:
        errors.append(f"{relative}: syntax error: {exc}")
        return errors

    parts = relative.parts
    layer = None
    if len(parts) >= 3 and parts[0] == "game" and parts[1] == "src":
        layer = parts[2]

    exception_classes: Set[str] = set()
    for node in tree.body:
        if isinstance(node, ast.ClassDef):
            for base in node.bases:
                base_name = _base_name(base)
                if base_name in {"Exception", "BaseException", *exception_classes} or base_name.endswith(("Error", "Exception")):
                    exception_classes.add(node.name)
                    break

    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                root = alias.name.split(".")[0]
                errors.extend(_check_import(relative, layer, root))
        elif isinstance(node, ast.ImportFrom):
            if node.level:
                errors.append(f"{relative}:{node.lineno}: relative imports are not allowed")
                continue
            root = (node.module or "").split(".")[0]
            if root:
                errors.extend(_check_import(relative, layer, root))

        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and layer is not None:
            body = _strip_docstring(node.body)
            if not body or all(_is_placeholder_statement(stmt) for stmt in body):
                errors.append(
                    f"{relative}:{node.lineno}: placeholder function {node.name!r} "
                    "has no implementation"
                )

        if isinstance(node, ast.ClassDef) and layer is not None:
            body = _strip_docstring(node.body)
            is_exception = node.name in exception_classes
            if not is_exception and (not body or all(isinstance(stmt, ast.Pass) for stmt in body)):
                errors.append(f"{relative}:{node.lineno}: empty placeholder class {node.name!r}")

    return errors


def _base_name(base: ast.expr) -> str:
    if isinstance(base, ast.Name):
        return base.id
    if isinstance(base, ast.Attribute):
        return base.attr
    return ""


def _check_import(relative: Path, layer: str | None, root: str) -> List[str]:
    if root in LOCAL_PACKAGES:
        if layer is None:
            return []
        allowed = LAYER_ALLOWED_IMPORTS.get(layer, set())
        if root not in allowed:
            return [
                f"{relative}: layer {layer!r} may not import internal package {root!r} "
                f"(allowed: {sorted(allowed) or 'stdlib only'})"
            ]
        return []
    if layer is not None and not _is_stdlib(root):
        return [
            f"{relative}: production code in layer {layer!r} may only import stdlib/internal "
            f"modules, found {root!r}"
        ]
    return []


def check_tree(repo_root: Path) -> List[str]:
    errors: List[str] = []

    for required in REQUIRED_CONTEXT_FILES:
        if not (repo_root / required).is_file():
            errors.append(f"missing required context file: {required}")

    for required in REQUIRED_CONFIG_FILES:
        if not (repo_root / required).is_file():
            errors.append(f"missing required config file: {required}")

    src_root = repo_root / "game" / "src"
    if src_root.is_dir():
        package_dirs = [p.name for p in src_root.iterdir() if p.is_dir() and not p.name.startswith("__")]
        for name in package_dirs:
            if name in sys.stdlib_module_names:
                errors.append(
                    f"game/src/{name}: package name shadows Python stdlib module; rename it"
                )

    for path in repo_root.rglob("__init__.py"):
        if any(part in path.parts for part in ("__pycache__", ".venv", ".git")) or ".worktrees" in path.parts or "worktrees" in path.parts:
            continue
        rel = path.relative_to(repo_root)
        allowed = rel.parts[:2] in {("game", "src"), ("game", "tests")}
        if not allowed:
            errors.append(
                f"{rel}: unexpected package marker; keep __init__.py only under game/src or game/tests"
            )

    targets = [
        repo_root / "game" / "src",
        repo_root / "game" / "tests",
        repo_root / "tools",
    ]
    for base in targets:
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*")):
            if not path.is_file() or "__pycache__" in path.parts:
                continue
            rel = path.relative_to(repo_root)
            if path.suffix in {".py", ".gd"}:
                if path.suffix == ".gd":
                    text = path.read_text(encoding="utf-8")
                    errors.extend(detect_markdown_disguise(rel, text))
                else:
                    errors.extend(check_python_file(path, rel))
            elif path.suffix == ".json":
                try:
                    json.loads(path.read_text(encoding="utf-8"))
                except json.JSONDecodeError as exc:
                    errors.append(f"{rel}: invalid JSON: {exc}")

    data_dir = repo_root / "game" / "data"
    if data_dir.is_dir():
        for path in sorted(data_dir.glob("*.json")):
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError as exc:
                errors.append(f"{path.relative_to(repo_root)}: invalid JSON: {exc}")
                continue
            if not isinstance(data, dict) or not data:
                errors.append(f"{path.relative_to(repo_root)}: content root must be a non-empty object")

    return errors


def main() -> int:
    errors = check_tree(REPO_ROOT)
    if errors:
        print("FAIL repository guardrails:")
        for error in errors:
            print(f"  - {error}")
        return 1
    print("PASS repository guardrails")
    return 0


if __name__ == "__main__":
    sys.exit(main())
