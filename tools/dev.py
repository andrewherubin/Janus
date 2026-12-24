"""
Janus Development CLI

Local development commands for static checks, testing, and validation.

Usage:
    python tools/dev.py verify     # Static checks + format/lint
    python tools/dev.py test       # Run unit/integration tests
    python tools/dev.py coverage   # Coverage assessment (Phase 0 only)
    python tools/dev.py multi --clients 2  # Multiplayer test harness
"""

import argparse
import subprocess
import sys
from pathlib import Path


def run_command(cmd: list[str], capture: bool = True) -> tuple[int, str, str]:
    """Run a command and return (exit_code, stdout, stderr)."""
    try:
        result = subprocess.run(
            cmd,
            cwd=Path(__file__).parent.parent,
            capture_output=capture,
            text=True,
            timeout=300,
        )
        return result.returncode, result.stdout, result.stderr
    except subprocess.TimeoutExpired:
        print(f"Command timed out: {' '.join(cmd)}")
        return -1, "", "TIMEOUT"
    except Exception as e:
        print(f"Command failed: {' '.join(cmd)}")
        return -1, "", str(e)


def verify() -> int:
    """Run static checks: format, lint, architecture, content validation."""
    errors = []

    # GDScript formatting check
    code, _, stderr = run_command(
        [sys.executable, "-m", "gdformat", "--check", "game/src/**/*.py", "tools/*.py"]
    )
    if code != 0:
        errors.append("GDScript formatting: " + stderr)

    # Lint check (gdlint)
    code, _, stderr = run_command(
        [sys.executable, "-m", "gdlint", "--check", "game/src/**/*.py"]
    )
    if code != 0:
        errors.append("Linting: " + stderr)

    # Architecture import check (Phase 1+)
    # code, _, stderr = run_command([sys.executable, "tools/check_architecture.py"])
    # if code != 0:
    #     errors.append("Architecture check: " + stderr)

    # Content validation (Phase 1+)
    # code, _, stderr = run_command([sys.executable, "tools/validate_content.py"])
    # if code != 0:
    #     errors.append("Content validation: " + stderr)

    return len(errors), "\n".join(errors) if errors else "All checks passed"


def test() -> int:
    """Run unit and integration tests."""
    code, stdout, stderr = run_command(
        [sys.executable, "-m", "gdUnit4", "--path", "game/src", "--output", "JUnitXML"]
    )
    return code if code != 0 else 0


def coverage() -> int:
    """Run coverage assessment (Phase 0 only, requires display)."""
    # TODO: Select tool after S2 spike completes
    code, stdout, stderr = run_command(
        [sys.executable, "-m", "coverage", "run", "--branch", "-m", "gdUnit4", "--path", "game/src"]
    )
    return code if code != 0 else 0


def multi_clients: int = None
    """Run multiplayer test harness with specified client count."""
    code, stdout, stderr = run_command(
        [sys.executable, "tools/test_multiplayer.py", "--clients", str(clients)]
    )
    return code if code != 0 else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Janus Development CLI")
    parser.add_argument("command", choices=["verify", "test", "coverage", "multi"],
                        help="Command to run")
    parser.add_argument("--clients", type=int, default=2, help="Number of clients for multiplayer test")

    args = parser.parse_args()

    commands = {
        "verify": verify,
        "test": test,
        "coverage": coverage,
        "multi": lambda: run_command([sys.executable, "tools/test_multiplayer.py", "--clients", str(args.clients)]),
    }

    code, _ = commands[args.command]()
    return code if isinstance(code, int) else 0


if __name__ == "__main__":
    sys.exit(main())
