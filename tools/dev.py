"""Janus Development CLI

Local development commands for static checks, testing, and multiplayer scenarios.

Usage:
    python tools/dev.py verify
    python tools/dev.py test
    python tools/dev.py multi --clients 2
    python tools/dev.py test-multiplayer --clients 2
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path
from typing import List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPO_ROOT / "game" / "tests" / "harness" / "test_multiplayer.py"


def run_command(cmd: List[str], capture: bool = True) -> Tuple[int, str, str]:
    """Run a command from the repo root and return (exit_code, stdout, stderr)."""
    try:
        result = subprocess.run(
            cmd,
            cwd=REPO_ROOT,
            capture_output=capture,
            text=True,
            timeout=300,
        )
        return result.returncode, result.stdout, result.stderr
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


def verify() -> int:
    """Compile all Python sources and validate content JSON files."""
    errors: List[str] = []

    code, stdout, stderr = run_command(
        [sys.executable, "-m", "compileall", "-q", "game/src", "game/tests", "tools"]
    )
    if code != 0:
        errors.append("Python compile check failed")
        _report_failure("compileall", code, stdout, stderr)

    content_check = (
        "import sys; sys.path.insert(0, 'game/src'); "
        "from content.loaders import load_all_content; load_all_content()"
    )
    code, stdout, stderr = run_command([sys.executable, "-c", content_check])
    if code != 0:
        errors.append("Content validation failed")
        _report_failure("content validation", code, stdout, stderr)

    if errors:
        print("\n".join(errors))
        return 1
    print("PASS All static checks passed")
    return 0


def test() -> int:
    """Run unit and integration tests with pytest."""
    code, stdout, stderr = run_command(
        [
            sys.executable,
            "-m",
            "pytest",
            "game/tests/unit",
            "game/tests/integration",
            "-v",
            "--tb=short",
        ],
        capture=False,
    )
    return code


def coverage() -> int:
    """Coverage assessment placeholder (no coverage tool configured yet)."""
    print("Coverage assessment is not configured yet; run 'python tools/dev.py test'.")
    return 0


def multi_clients(clients: Optional[int], scenarios: List[str]) -> int:
    """Run deterministic multiplayer scenarios through the test harness."""
    cmd = [sys.executable, str(HARNESS)]
    for scenario in scenarios:
        cmd.extend(["--scenario", scenario])
    if clients is not None:
        cmd.extend(["--clients", str(clients)])
    code, stdout, stderr = run_command(cmd, capture=False)
    return code


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Janus Development CLI")
    parser.add_argument(
        "command",
        choices=["verify", "test", "coverage", "multi", "test-multiplayer"],
        help="Command to run",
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

    args = parser.parse_args(argv)

    if args.command == "verify":
        return verify()
    if args.command == "test":
        return test()
    if args.command == "coverage":
        return coverage()
    return multi_clients(args.clients, args.scenario)


if __name__ == "__main__":
    sys.exit(main())
