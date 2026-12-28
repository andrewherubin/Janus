"""Unit and integration test runner.

Run from anywhere: ``python game/tests/test_runner.py``.
Delegates to the sharded dev CLI so the convenience runner uses the same
parallel defaults and coverage-safe file selection as ``python tools/dev.py test``.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]


def run_tests() -> bool:
    """Run all unit and integration tests via tools/dev.py from the repo root."""
    result = subprocess.run(
        [sys.executable, str(REPO_ROOT / "tools" / "dev.py"), "test"],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        timeout=1800,
    )
    if result.stdout:
        print(result.stdout)
    if result.stderr:
        print(result.stderr, file=sys.stderr)
    if result.returncode != 0:
        print("FAIL Unit/integration tests failed")
        return False
    print("PASS All unit and integration tests passed")
    return True


if __name__ == "__main__":
    try:
        ok = run_tests()
    except Exception as exc:  # pragma: no cover - CLI safety net
        print(f"FAIL Test runner error: {exc}")
        ok = False
    sys.exit(0 if ok else 1)
