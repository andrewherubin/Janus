"""Janus Development CLI

Local development commands for static checks, testing, and multiplayer scenarios.

Usage:
    python tools/dev.py verify
    python tools/dev.py test
    python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
    python tools/dev.py coverage
    python tools/dev.py godot-test
    python tools/dev.py godot-test --godot "C:\\path\\to\\Godot_v4.8-stable_win64_console.exe"
    python tools/dev.py multi --clients 2
    python tools/dev.py test-multiplayer --clients 2
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import time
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
            timeout=1800,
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


def _run_gate(label: str, cmd: List[str]) -> bool:
    code, stdout, stderr = run_command(cmd)
    if code != 0:
        _report_failure(label, code, stdout, stderr)
        return False
    if stdout.strip():
        print(stdout.strip())
    return True


def verify() -> int:
    """Compile Python, run repository guardrails, and validate content."""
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
    for label, cmd in checks:
        if not _run_gate(label, cmd):
            failed = True

    if failed:
        print("FAIL static verification failed")
        return 1
    print("PASS All static checks passed")
    return 0


def test(paths: List[str]) -> int:
    """Run pytest on the given paths (defaults to unit + integration suites)."""
    targets = paths or ["game/tests/unit", "game/tests/integration"]
    code, _, _ = run_command(
        [sys.executable, "-m", "pytest", *targets, "-v", "--tb=short"],
        capture=False,
    )
    return code


def coverage() -> int:
    """Run unit/integration tests under branch coverage and enforce the threshold."""
    code, _, _ = run_command(
        [
            sys.executable,
            "-m",
            "coverage",
            "run",
            "--rcfile",
            str(REPO_ROOT / ".coveragerc"),
            "-m",
            "pytest",
            "game/tests/unit",
            "game/tests/integration",
            "-q",
        ],
        capture=False,
    )
    if code != 0:
        print(f"FAIL coverage test run (exit {code})")
        return code

    code, _, _ = run_command(
        [
            sys.executable,
            "-m",
            "coverage",
            "report",
            "--rcfile",
            str(REPO_ROOT / ".coveragerc"),
        ],
        capture=False,
    )
    if code != 0:
        print(f"FAIL coverage threshold not met (exit {code})")
        return code

    print("PASS coverage gate")
    return 0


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
    if explicit:
        return explicit
    env = os.environ.get("GODOT_BIN")
    if env:
        return env
    for name in ("godot", "godot4", "godot4.8"):
        found = shutil.which(name)
        if found:
            return found
    return None


def godot_test(godot_bin: Optional[str]) -> int:
    """Run GDScript tests with the headless Godot test runner."""
    resolved = _resolve_godot_bin(godot_bin)
    if not resolved:
        print("FAIL Godot executable not found. Set GODOT_BIN or pass --godot <path>.")
        return 1
    cmd = [
        resolved,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "res://tests/run_tests.gd",
    ]
    code, _, _ = run_command(cmd, capture=False)
    if code != 0:
        print(f"FAIL godot tests (exit {code})")
        return code
    print("PASS godot tests")
    return 0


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

    host_cmd = [resolved, "--path", str(REPO_ROOT), "--user-data-dir", str(host_dir)]
    client_cmd = [resolved, "--path", str(REPO_ROOT), "--user-data-dir", str(client_dir)]

    print("Janus 2-instance ENet smoke (manual)")
    print("1. Start HOST instance: Hub -> Multiplayer Lobby -> Host Session -> Toggle Lock-In")
    print("2. Start CLIENT instance: Hub -> Multiplayer Lobby -> Join Session (127.0.0.1) -> Toggle Lock-In")
    print("3. On HOST: Start Mission. Verify both load mission, positions sync, objective/enemy/fail/extract state stays consistent.")
    print("4. Verify disconnect: close host/client; other side should show session error / return safely.")
    print("")
    print("Host command:")
    print(" ".join(host_cmd))
    print("Client command:")
    print(" ".join(client_cmd))

    if auto:
        host_auto = [
            resolved,
            "--headless",
            "--path",
            str(REPO_ROOT),
            "--user-data-dir",
            str(host_dir),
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
            "--user-data-dir",
            str(client_dir),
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
            host_proc = subprocess.Popen(host_auto, cwd=str(REPO_ROOT), stdout=ho, stderr=he, text=True)
            # small delay so host listens
            time.sleep(1.0)
            with client_out_path.open("w", encoding="utf-8") as co, client_err_path.open("w", encoding="utf-8") as ce:
                client_proc = subprocess.Popen(client_auto, cwd=str(REPO_ROOT), stdout=co, stderr=ce, text=True)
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

    subprocess.Popen(host_cmd, cwd=str(REPO_ROOT))
    subprocess.Popen(client_cmd, cwd=str(REPO_ROOT))
    print("PASS launched 2 Godot instances")
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Janus Development CLI")
    parser.add_argument(
        "command",
        choices=["verify", "test", "coverage", "godot-test", "net-smoke", "multi", "test-multiplayer"],
        help="Command to run",
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Optional pytest paths for the 'test' command",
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
        help="Path to Godot executable for 'godot-test'/'net-smoke' (or set GODOT_BIN)",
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

    args = parser.parse_args(argv)

    if args.command == "verify":
        return verify()
    if args.command == "test":
        return test(args.paths)
    if args.command == "coverage":
        return coverage()
    if args.command == "godot-test":
        return godot_test(args.godot)
    if args.command == "net-smoke":
        return net_smoke(args.godot, args.launch, args.auto, args.mode)
    return multi_clients(args.clients, args.scenario)


if __name__ == "__main__":
    sys.exit(main())
