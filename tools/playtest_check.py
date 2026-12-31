"""Local-only QA, diagnostics, and save-recovery helper for Janus.

Runs the automated quality gates, verifies a release package, inspects local
saves/backups, and prints manual QA paths. Stdlib only, no network calls, no
telemetry. Run from the repository root:

    python tools/playtest_check.py checks
    python tools/playtest_check.py checks --skip-godot
    python tools/playtest_check.py save
    python tools/playtest_check.py save --save-dir <path> --backup-out <dir>
    python tools/playtest_check.py save --save-dir <path> --recover
    python tools/playtest_check.py release --build --out-dir dist
    python tools/playtest_check.py release --verify --out-dir dist
    python tools/playtest_check.py checklist
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
GAME_SRC = REPO_ROOT / "game" / "src"
if str(GAME_SRC) not in sys.path:
    sys.path.insert(0, str(GAME_SRC))
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_release  # noqa: E402
from platform_services import save as save_service  # noqa: E402

BACKUP_PATTERNS = ("save.json.bak.*", "save.bak.*")


class PlaytestCheckError(Exception):
    """Raised when a local QA/diagnostic operation cannot be completed."""


@dataclass
class GateResult:
    name: str
    status: str
    detail: str = ""
    seconds: float = 0.0


@dataclass
class SaveInspection:
    directory: Path
    exists: bool
    save_path: Path
    save_exists: bool
    save_valid: bool
    save_error: str = ""
    backups: List[Path] = field(default_factory=list)
    valid_backups: List[Path] = field(default_factory=list)
    invalid_backups: List[Path] = field(default_factory=list)
    newest_valid_backup: Optional[Path] = None
    journal_path: Path = Path("journal.json")
    journal_exists: bool = False
    journal_valid: bool = True
    journal_entries: int = 0
    journal_error: str = ""
    issues: List[str] = field(default_factory=list)


def godot_user_data_dir(
    platform_name: Optional[str] = None,
    env: Optional[Dict[str, str]] = None,
    home: Optional[Path] = None,
) -> Path:
    """Return the local Godot user:// data folder for the Janus project."""
    platform = (platform_name or sys.platform).lower()
    environment = env if env is not None else os.environ
    home_dir = home if home is not None else Path.home()
    if platform.startswith("win"):
        appdata = environment.get("APPDATA")
        base = Path(appdata) if appdata else home_dir / "AppData" / "Roaming"
        return base / "Godot" / "app_userdata" / "Janus"
    if platform == "darwin":
        return home_dir / "Library" / "Application Support" / "Godot" / "app_userdata" / "Janus"
    xdg = environment.get("XDG_DATA_HOME")
    base = Path(xdg) if xdg else home_dir / ".local" / "share"
    return base / "godot" / "app_userdata" / "Janus"


def python_save_dir(env: Optional[Dict[str, str]] = None, home: Optional[Path] = None) -> Path:
    """Return the Python core save folder (JANUS_SAVE_DIR or ~/.janus)."""
    environment = env if env is not None else os.environ
    configured = environment.get("JANUS_SAVE_DIR")
    if configured:
        return Path(configured)
    home_dir = home if home is not None else Path.home()
    return home_dir / ".janus"


def resolve_default_save_dir() -> Path:
    """Pick the most relevant local save folder when --save-dir is omitted."""
    godot_dir = godot_user_data_dir()
    if godot_dir.exists():
        return godot_dir
    py_dir = python_save_dir()
    if py_dir.exists():
        return py_dir
    return godot_dir


def _validate_profile_json(path: Path) -> Tuple[bool, str]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        return False, str(exc)
    if not save_service.validate_profile(data):
        return False, "save file failed schema validation"
    return True, ""


def inspect_save_dir(save_dir: Path) -> SaveInspection:
    """Inspect local save/journal files and backups without modifying anything."""
    directory = Path(save_dir)
    save_path = directory / "save.json"
    journal_path = directory / "journal.json"
    inspection = SaveInspection(
        directory=directory,
        exists=directory.is_dir(),
        save_path=save_path,
        save_exists=save_path.is_file(),
        save_valid=False,
        journal_path=journal_path,
    )
    if not inspection.exists:
        inspection.issues.append(f"save directory not found: {directory}")
        return inspection

    if inspection.save_exists:
        valid, error = _validate_profile_json(save_path)
        inspection.save_valid = valid
        inspection.save_error = error
        if not valid:
            inspection.issues.append(f"save.json is invalid: {error}")
    else:
        inspection.issues.append("save.json not found (fresh profile or not created yet)")

    backup_paths: List[Path] = []
    for pattern in BACKUP_PATTERNS:
        backup_paths.extend(directory.glob(pattern))
    inspection.backups = sorted(set(backup_paths), key=lambda item: item.name, reverse=True)
    for backup in inspection.backups:
        valid, _ = _validate_profile_json(backup)
        if valid:
            inspection.valid_backups.append(backup)
        else:
            inspection.invalid_backups.append(backup)
    if inspection.valid_backups:
        inspection.newest_valid_backup = inspection.valid_backups[0]
    elif inspection.backups:
        inspection.issues.append("backup files exist but none contain a valid profile")
    elif inspection.save_exists and not inspection.save_valid:
        inspection.issues.append("no valid backup is available to recover the save")

    if journal_path.is_file():
        inspection.journal_exists = True
        try:
            journal_data = json.loads(journal_path.read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            inspection.journal_valid = False
            inspection.journal_error = str(exc)
            inspection.issues.append(f"journal.json is invalid: {inspection.journal_error}")
        else:
            if isinstance(journal_data, list):
                inspection.journal_entries = len(journal_data)
            else:
                inspection.journal_valid = False
                inspection.journal_error = "journal.json root is not a list"
                inspection.issues.append(f"journal.json is invalid: {inspection.journal_error}")
    return inspection


def inspection_ok(inspection: SaveInspection) -> bool:
    """True when the local save state is healthy or simply not created yet."""
    if not inspection.exists:
        return False
    if inspection.journal_exists and not inspection.journal_valid:
        return False
    if not inspection.save_exists:
        return True
    return inspection.save_valid


def inspection_to_dict(inspection: SaveInspection) -> Dict[str, object]:
    return {
        "directory": str(inspection.directory),
        "exists": inspection.exists,
        "save_exists": inspection.save_exists,
        "save_valid": inspection.save_valid,
        "save_error": inspection.save_error,
        "backups": [str(path) for path in inspection.backups],
        "valid_backups": [str(path) for path in inspection.valid_backups],
        "invalid_backups": [str(path) for path in inspection.invalid_backups],
        "newest_valid_backup": str(inspection.newest_valid_backup) if inspection.newest_valid_backup else "",
        "journal_exists": inspection.journal_exists,
        "journal_valid": inspection.journal_valid,
        "journal_entries": inspection.journal_entries,
        "journal_error": inspection.journal_error,
        "issues": list(inspection.issues),
        "ok": inspection_ok(inspection),
    }


def format_save_report(inspection: SaveInspection) -> str:
    lines = [
        f"Save directory: {inspection.directory}",
        f"save.json: {'present' if inspection.save_exists else 'missing'}"
        + (f" ({'valid' if inspection.save_valid else 'INVALID: ' + inspection.save_error})" if inspection.save_exists else ""),
        f"Backups: {len(inspection.backups)} total, {len(inspection.valid_backups)} valid",
    ]
    if inspection.newest_valid_backup is not None:
        lines.append(f"Newest valid backup: {inspection.newest_valid_backup}")
    lines.append(
        f"journal.json: {'present' if inspection.journal_exists else 'missing'}"
        + (f" ({inspection.journal_entries} entries)" if inspection.journal_exists and inspection.journal_valid else "")
    )
    if inspection.issues:
        lines.append("Issues:")
        for issue in inspection.issues:
            lines.append(f"  - {issue}")
    else:
        lines.append("Result: OK")
    return "\n".join(lines)


def export_save_backup(
    save_dir: Path,
    out_dir: Optional[Path] = None,
    stamp: Optional[str] = None,
) -> Path:
    """Copy local save, journal, and backup files into a local diagnostics folder."""
    source = Path(save_dir)
    if not source.is_dir():
        raise PlaytestCheckError(f"save directory not found: {source}")
    timestamp = stamp or datetime.now().strftime("%Y%m%d-%H%M%S")
    if out_dir is None:
        base = Path(os.environ.get("TEMP") or tempfile.gettempdir()) / "Janus-save-backups"
        destination = base / f"janus-save-{timestamp}"
    else:
        destination = Path(out_dir)
    destination.mkdir(parents=True, exist_ok=True)
    files = [source / "save.json", source / "journal.json"]
    for pattern in BACKUP_PATTERNS:
        files.extend(source.glob(pattern))
    copied = 0
    for path in sorted(set(files)):
        if path.is_file():
            shutil.copy2(path, destination / path.name)
            copied += 1
    if copied == 0:
        raise PlaytestCheckError(f"no save, journal, or backup files found in {source}")
    return destination


def recover_save_from_backup(save_dir: Path, stamp: Optional[str] = None) -> Dict[str, object]:
    """Restore the newest valid backup over a corrupt/missing save.json.

    The invalid save (if any) is preserved next to it as save.json.corrupt-<stamp>.
    Returns a result dictionary; never deletes the original corrupt save.
    """
    directory = Path(save_dir)
    inspection = inspect_save_dir(directory)
    if inspection.save_valid:
        return {
            "recovered": False,
            "message": "save.json is already valid; no recovery needed.",
            "backup": "",
            "corrupt_copy": "",
        }
    if inspection.newest_valid_backup is None:
        return {
            "recovered": False,
            "message": "no valid backup is available; left existing files unchanged.",
            "backup": "",
            "corrupt_copy": "",
        }
    timestamp = stamp or datetime.now().strftime("%Y%m%d-%H%M%S")
    corrupt_copy = ""
    if inspection.save_path.is_file():
        corrupt_path = directory / f"save.json.corrupt-{timestamp}"
        shutil.copy2(inspection.save_path, corrupt_path)
        corrupt_copy = str(corrupt_path)
    temp_path = directory / "save.json.recover.tmp"
    shutil.copy2(inspection.newest_valid_backup, temp_path)
    os.replace(temp_path, inspection.save_path)
    return {
        "recovered": True,
        "message": f"restored save.json from {inspection.newest_valid_backup.name}",
        "backup": str(inspection.newest_valid_backup),
        "corrupt_copy": corrupt_copy,
    }


def resolve_godot_binary(explicit: Optional[str] = None) -> Optional[str]:
    if explicit:
        return explicit
    env_bin = os.environ.get("GODOT_BIN")
    if env_bin:
        return env_bin
    for name in ("godot", "godot4", "godot4.8"):
        found = shutil.which(name)
        if found:
            return found
    return None


def _tail(text: str, max_lines: int = 30) -> str:
    lines = [line for line in text.splitlines() if line.strip()]
    if len(lines) <= max_lines:
        return "\n".join(lines)
    return "\n".join(lines[-max_lines:])


def _run_local_command(
    cmd: Sequence[str],
    repo_root: Path,
    timeout_seconds: float = 900.0,
) -> Tuple[int, str, str]:
    try:
        completed = subprocess.run(
            list(cmd),
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            timeout=timeout_seconds,
        )
        return completed.returncode, completed.stdout, completed.stderr
    except subprocess.TimeoutExpired:
        return -1, "", f"command timed out after {int(timeout_seconds)}s"
    except OSError as exc:
        return -1, "", str(exc)


def run_gate(
    name: str,
    cmd: Sequence[str],
    repo_root: Path,
    execute: Callable[[Sequence[str], Path], Tuple[int, str, str]] = _run_local_command,
    print_fn: Callable[[str], None] = print,
    timeout_seconds: float = 900.0,
) -> GateResult:
    start = time.monotonic()
    code, stdout, stderr = execute(cmd, repo_root)
    elapsed = round(time.monotonic() - start, 2)
    if code == 0:
        return GateResult(name=name, status="PASS", detail="", seconds=elapsed)
    detail = _tail((stdout or "") + "\n" + (stderr or ""))
    print_fn(f"FAIL {name}")
    if detail:
        print_fn(detail)
    return GateResult(name=name, status="FAIL", detail=detail, seconds=elapsed)


def run_checks(
    repo_root: Path,
    godot_bin: Optional[str] = None,
    skip_coverage: bool = False,
    skip_godot: bool = False,
    require_godot: bool = False,
    execute: Callable[[Sequence[str], Path], Tuple[int, str, str]] = _run_local_command,
    print_fn: Callable[[str], None] = print,
) -> List[GateResult]:
    """Run local automated QA gates and return their results."""
    root = Path(repo_root)
    python = sys.executable
    commands: List[Tuple[str, List[str]]] = [
        ("verify", [python, "tools/dev.py", "verify"]),
    ]
    if skip_coverage:
        commands.append(("python tests", [python, "tools/dev.py", "test"]))
    else:
        commands.append(("coverage >=95%", [python, "tools/dev.py", "coverage"]))
    commands.append(("multiplayer harness", [python, "game/tests/harness/test_multiplayer.py"]))
    results: List[GateResult] = []
    for name, cmd in commands:
        result = run_gate(name, cmd, root, execute=execute, print_fn=print_fn)
        results.append(result)
        if result.status == "PASS":
            print_fn(f"PASS {name}")

    release_out = tempfile.mkdtemp(prefix="janus-release-check-")
    try:
        build_cmd = [
            python,
            "tools/build_release.py",
            "--repo-root",
            str(root),
            "--out-dir",
            release_out,
        ]
        try:
            build_release.read_version(root)
        except build_release.ReleaseError:
            build_cmd += ["--version", "0.0.0-local"]
        build_result = run_gate("release build", build_cmd, root, execute=execute, print_fn=print_fn)
        results.append(build_result)
        if build_result.status == "PASS":
            print_fn("PASS release build")
            verify_cmd = build_cmd + ["--verify"]
            verify_result = run_gate("release verify", verify_cmd, root, execute=execute, print_fn=print_fn)
            results.append(verify_result)
            if verify_result.status == "PASS":
                print_fn("PASS release verify")
    finally:
        if Path(release_out).exists():
            shutil.rmtree(release_out, ignore_errors=True)

    resolved_godot = resolve_godot_binary(godot_bin)
    godot_gates = [
        ("godot tests", "godot-test", []),
        ("net smoke lobby", "net-smoke", ["--auto"]),
        ("net smoke mission", "net-smoke", ["--auto", "--mode", "mission"]),
    ]
    if skip_godot:
        for name, _, _ in godot_gates:
            results.append(GateResult(name=name, status="SKIP", detail="--skip-godot"))
    elif not resolved_godot:
        detail = "Godot 4.8 not found; set GODOT_BIN or pass --godot"
        for name, _, _ in godot_gates:
            results.append(
                GateResult(name=name, status="FAIL" if require_godot else "SKIP", detail=detail)
            )
            print_fn(f"{'FAIL' if require_godot else 'SKIP'} {name}: {detail}")
    else:
        import_result = run_gate(
            "godot import",
            [resolved_godot, "--headless", "--path", str(root), "--import", "--quit"],
            root,
            execute=execute,
            print_fn=print_fn,
        )
        if import_result.status == "PASS":
            print_fn("PASS godot import")
        else:
            print_fn("WARN godot import returned nonzero; continuing with tests")
        for name, command, extra in godot_gates:
            cmd = [python, "tools/dev.py", command, *extra, "--godot", resolved_godot]
            result = run_gate(name, cmd, root, execute=execute, print_fn=print_fn)
            results.append(result)
            if result.status == "PASS":
                print_fn(f"PASS {name}")
    return results


def format_results(results: Sequence[GateResult]) -> str:
    lines = ["Local QA check summary:"]
    counts = {"PASS": 0, "FAIL": 0, "SKIP": 0}
    for result in results:
        counts[result.status] = counts.get(result.status, 0) + 1
        suffix = f" ({result.seconds:.2f}s)" if result.seconds else ""
        detail = f" - {result.detail}" if result.detail and result.status != "PASS" else ""
        lines.append(f"  {result.status}: {result.name}{suffix}{detail}")
    lines.append(f"Total: {counts['PASS']} passed, {counts['FAIL']} failed, {counts['SKIP']} skipped")
    return "\n".join(lines)


def format_checklist() -> str:
    godot_dir = godot_user_data_dir()
    py_dir = python_save_dir()
    return "\n".join(
        [
            "Manual QA checklists (cannot be fully automated): docs/PLAYTEST.md",
            "  - Mouse capture/focus, pause/briefing transitions, controls feel",
            "  - 2-PC LAN host/join/lock/start/mission/disconnect/version mismatch (docs/context/NET_SMOKE.md)",
            "  - Reference GPU 1080p performance/visual review of all four sectors and weather presets",
            "  - Listening QA (audio is not present in this build; re-run when audio lands)",
            "  - Installer/update/rollback smoke on a clean Windows PC (spaces/non-ASCII install path)",
            "  - Accessibility/contrast/keyboard focus at 1280x720 and 1920x1080",
            "",
            "Local-only paths (no telemetry or cloud storage):",
            f"  Godot saves/logs: {godot_dir}",
            f"  Python core saves: {py_dir}",
            "  Save backups: save.json.bak.* / save.bak.* next to save.json",
            f"  Diagnostics backups: python tools/playtest_check.py save --backup-out <dir>",
            "  Release artifacts: python tools/build_release.py --out-dir dist",
        ]
    )


def _print_save_command(args: argparse.Namespace) -> int:
    save_dir = Path(args.save_dir) if args.save_dir else resolve_default_save_dir()
    exit_code = 0
    if args.backup_out:
        try:
            destination = export_save_backup(save_dir, Path(args.backup_out))
        except PlaytestCheckError as exc:
            print(f"FAIL save backup: {exc}")
            return 1
        print(f"PASS save backup exported: {destination}")
    if args.recover:
        result = recover_save_from_backup(save_dir)
        print(("PASS " if result["recovered"] else "INFO ") + str(result["message"]))
        if result["corrupt_copy"]:
            print(f"Preserved corrupt save: {result['corrupt_copy']}")
        if not result["recovered"] and not result["message"].startswith("save.json is already valid"):
            exit_code = 1
    inspection = inspect_save_dir(save_dir)
    if args.json:
        print(json.dumps(inspection_to_dict(inspection), indent=2, sort_keys=True))
    else:
        print(format_save_report(inspection))
    if exit_code == 0 and not inspection_ok(inspection):
        exit_code = 1
    return exit_code


def _print_release_command(args: argparse.Namespace) -> int:
    repo_root = Path(args.repo_root).resolve()
    out_dir = Path(args.out_dir) if args.out_dir else None
    version = getattr(args, "version", None)
    try:
        if args.verify:
            manifest = build_release.verify_release(repo_root, out_dir, version_override=version)
            print(
                f"PASS release verification version={manifest['version']} "
                f"files={manifest['file_count']}"
            )
            return 0
        artifacts = build_release.build_release(repo_root, out_dir, version_override=version)
        manifest = build_release.verify_release(
            repo_root, artifacts.out_dir, version_override=version
        )
        print(
            f"PASS release build+verify version={manifest['version']} "
            f"package={artifacts.package_path.name} files={manifest['file_count']} "
            f"out={artifacts.out_dir}"
        )
        return 0
    except build_release.ReleaseError as exc:
        print(f"FAIL release: {exc}")
        return 1


def _print_checks_command(args: argparse.Namespace) -> int:
    repo_root = Path(args.repo_root).resolve()
    results = run_checks(
        repo_root,
        godot_bin=args.godot,
        skip_coverage=args.skip_coverage,
        skip_godot=args.skip_godot,
        require_godot=args.require_godot,
    )
    print(format_results(results))
    return 1 if any(result.status == "FAIL" for result in results) else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Local-only Janus QA, save diagnostics, and release verification."
    )
    subparsers = parser.add_subparsers(dest="command")

    checks = subparsers.add_parser("checks", help="Run local automated QA gates")
    checks.add_argument("--repo-root", default=str(REPO_ROOT))
    checks.add_argument("--godot", default=None, help="Path to Godot 4.8 executable")
    checks.add_argument("--skip-coverage", action="store_true")
    checks.add_argument("--skip-godot", action="store_true")
    checks.add_argument("--require-godot", action="store_true")
    checks.set_defaults(handler=_print_checks_command)

    save = subparsers.add_parser("save", help="Inspect/back up/recover local saves")
    save.add_argument("--save-dir", default=None)
    save.add_argument("--backup-out", default=None, help="Export local save backup to this directory")
    save.add_argument("--recover", action="store_true", help="Restore newest valid backup over corrupt save.json")
    save.add_argument("--json", action="store_true", help="Print machine-readable inspection JSON")
    save.set_defaults(handler=_print_save_command)

    release = subparsers.add_parser("release", help="Build or verify versioned release artifacts")
    release.add_argument("--repo-root", default=str(REPO_ROOT))
    release.add_argument("--out-dir", default=None)
    release.add_argument(
        "--version",
        default=None,
        help="Release version (defaults to repo VERSION or latest release tag)",
    )
    release.add_argument("--verify", action="store_true", help="Verify existing artifacts instead of building")
    release.set_defaults(handler=_print_release_command)

    checklist = subparsers.add_parser("checklist", help="Print manual QA checklist and local paths")
    checklist.set_defaults(handler=lambda args: (print(format_checklist()) or 0))
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    if not getattr(args, "command", None):
        parser.print_help()
        return 2
    return int(args.handler(args))


if __name__ == "__main__":
    sys.exit(main())
