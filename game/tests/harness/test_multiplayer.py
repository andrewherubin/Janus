"""Multiplayer Test Harness — deterministic host-authoritative scenarios.

This harness exercises the pure-Python session rules in ``net.transport``.
It requires no Godot install or network sockets, so it runs identically on
developer machines and GitHub-hosted runners. The real ENet/Godot transport
will later drive the same ``GameSession`` state machine.

Usage:
    python game/tests/harness/test_multiplayer.py
    python game/tests/harness/test_multiplayer.py --scenario test_01_single_client_connect
    python game/tests/harness/test_multiplayer.py \
        --scenario test_01_single_client_connect --scenario test_02_lockin_enforced
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path
from typing import Callable, Dict, List, Tuple

# Allow running directly from the repo root or CI without installing packages.
_SRC = Path(__file__).resolve().parents[2] / "src"
if str(_SRC) not in sys.path:
    sys.path.insert(0, str(_SRC))

from net.transport import (  # noqa: E402
    MAX_CLIENTS,
    GameSession,
    SessionState,
)


def _connect_clients(session: GameSession, count: int) -> List[str]:
    errors: List[str] = []
    for i in range(count):
        ok, reason = session.connect(f"client_{i}")
        if not ok:
            errors.append(f"client_{i} failed to connect: {reason}")
    return errors


def _lock_in_all(session: GameSession) -> List[str]:
    errors: List[str] = []
    for player_id in list(session.connected_players):
        if not session.lock_in(player_id.player_id):
            errors.append(f"{player_id.player_id} failed to lock in")
    return errors


def scenario_single_client_connect() -> Tuple[List[str], Dict]:
    session = GameSession()
    errors = _connect_clients(session, 1)
    if session.player_count != 2:
        errors.append(f"expected 2 players, got {session.player_count}")
    if session.client_count != 1:
        errors.append(f"expected 1 client, got {session.client_count}")
    return errors, {"player_count": session.player_count}


def scenario_lockin_enforced() -> Tuple[List[str], Dict]:
    session = GameSession()
    errors = _connect_clients(session, 2)

    ok, reason = session.start_mission("contract_0")
    if ok or reason != "not_all_locked_in":
        errors.append(f"mission started without lock-in (ok={ok}, reason={reason})")

    if not session.lock_in("host"):
        errors.append("host failed to lock in")
    ok, reason = session.start_mission("contract_0")
    if ok or reason != "not_all_locked_in":
        errors.append(f"mission started with clients unlocked (ok={ok}, reason={reason})")

    errors.extend(_lock_in_all(session))
    if not session.all_locked_in():
        errors.append("all_locked_in is False after locking everyone")
    ok, reason = session.start_mission("contract_0")
    if not ok or session.state != SessionState.MISSION:
        errors.append(f"mission failed to start after lock-in (ok={ok}, reason={reason})")
    return errors, {"state": session.state.value}


def scenario_mission_start_six_clients() -> Tuple[List[str], Dict]:
    session = GameSession()
    errors = _connect_clients(session, MAX_CLIENTS)
    if session.player_count != MAX_CLIENTS + 1:
        errors.append(f"expected {MAX_CLIENTS + 1} players, got {session.player_count}")

    ok, reason = session.connect("overflow_client")
    if ok or reason != "party_full":
        errors.append(f"overflow client was not rejected (ok={ok}, reason={reason})")

    errors.extend(_lock_in_all(session))
    ok, reason = session.start_mission("contract_0")
    if not ok or reason != "mission_started":
        errors.append(f"full-party mission failed to start (ok={ok}, reason={reason})")
    if session.state != SessionState.MISSION:
        errors.append(f"expected MISSION state, got {session.state}")
    return errors, {"player_count": session.player_count, "state": session.state.value}


def scenario_late_join_rejected() -> Tuple[List[str], Dict]:
    session = GameSession()
    errors = _connect_clients(session, 1)
    errors.extend(_lock_in_all(session))
    ok, reason = session.start_mission("contract_0")
    if not ok:
        errors.append(f"mission failed to start: {reason}")

    ok, reason = session.connect("late_client")
    if ok or reason != "late_join_rejected":
        errors.append(f"late join was not rejected (ok={ok}, reason={reason})")
    if "late_client" in session.players:
        errors.append("late_client was added to the session")
    return errors, {"late_join_result": reason}


def scenario_host_loss_session_end() -> Tuple[List[str], Dict]:
    session = GameSession()
    errors = _connect_clients(session, 2)
    errors.extend(_lock_in_all(session))
    ok, reason = session.start_mission("contract_0")
    if not ok:
        errors.append(f"mission failed to start: {reason}")

    outcome = session.disconnect("host")
    if outcome != "session_ended":
        errors.append(f"expected session_ended, got {outcome}")
    if session.state != SessionState.ENDED or not session.is_ended:
        errors.append(f"session should be ENDED, got {session.state}")
    if session.end_reason != "host_disconnected":
        errors.append(f"unexpected end reason: {session.end_reason}")
    return errors, {"state": session.state.value, "end_reason": session.end_reason}


SCENARIOS: Dict[str, Callable[[], Tuple[List[str], Dict]]] = {
    "test_01_single_client_connect": scenario_single_client_connect,
    "test_02_lockin_enforced": scenario_lockin_enforced,
    "test_03_mission_start_6_players": scenario_mission_start_six_clients,
    "test_04_late_join_rejected": scenario_late_join_rejected,
    "test_05_host_loss_session_end": scenario_host_loss_session_end,
}

# Scenario IDs referenced in older design docs.
ALIASES = {
    "test_01_connect": "test_01_single_client_connect",
    "test_02_lockin_gating": "test_02_lockin_enforced",
    "test_03_mission_start": "test_03_mission_start_6_players",
    "test_04_late_join_reject": "test_04_late_join_rejected",
    "test_06_host_loss_session_end": "test_05_host_loss_session_end",
}


def run_scenario(scenario_id: str) -> Tuple[bool, List[str], Dict]:
    """Execute a named scenario and return (passed, errors, state)."""
    canonical = ALIASES.get(scenario_id, scenario_id)
    runner = SCENARIOS.get(canonical)
    if runner is None:
        return False, [f"Unknown scenario: {scenario_id}"], {}

    started = time.perf_counter()
    try:
        errors, state = runner()
    except Exception as exc:  # keep the CLI reporting instead of crashing
        errors, state = [f"{type(exc).__name__}: {exc}"], {}
    state = dict(state)
    state["duration_ms"] = round((time.perf_counter() - started) * 1000, 3)
    return not errors, errors, state


def run_all_tests() -> int:
    failures = 0
    for scenario_id in SCENARIOS:
        passed, errors, state = run_scenario(scenario_id)
        if passed:
            print(f"PASS {scenario_id} {state}")
        else:
            failures += 1
            print(f"FAIL {scenario_id}:")
            for error in errors:
                print(f"  - {error}")
    return failures


def main(argv: List[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Janus deterministic multiplayer test harness")
    parser.add_argument(
        "--scenario",
        action="append",
        default=[],
        help="Scenario ID to run (repeatable). Defaults to all scenarios.",
    )
    parser.add_argument(
        "--clients",
        type=int,
        default=None,
        help="Accepted for compatibility; each scenario defines its own party size.",
    )
    args = parser.parse_args(argv)

    if not args.scenario:
        return 1 if run_all_tests() else 0

    failures = 0
    for scenario_id in args.scenario:
        passed, errors, state = run_scenario(scenario_id)
        if passed:
            print(f"PASS {scenario_id} {state}")
        else:
            failures += 1
            print(f"FAIL {scenario_id}:")
            for error in errors:
                print(f"  - {error}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
