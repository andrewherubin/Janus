"""Unit tests — host-authoritative multiplayer session rules."""

from net.transport import (
    MAX_PLAYERS,
    PROTOCOL_VERSION,
    GameSession,
    SessionState,
)


def _full_session(clients: int = 2) -> GameSession:
    session = GameSession()
    for i in range(clients):
        ok, reason = session.connect(f"client_{i}")
        assert ok, reason
    return session


class TestHandshake:
    def test_client_connects_with_matching_versions(self):
        session = GameSession()
        ok, reason = session.connect("client_1")
        assert ok is True
        assert reason == "connected"
        assert session.player_count == 2
        assert session.client_count == 1

    def test_protocol_version_mismatch_rejected(self):
        session = GameSession()
        ok, reason = session.connect("client_1", protocol_version=PROTOCOL_VERSION + 1)
        assert ok is False
        assert reason == "protocol_version_mismatch"

    def test_app_and_content_version_mismatch_rejected(self):
        session = GameSession()
        assert session.connect("c1", app_version="9.9.9")[1] == "app_version_mismatch"
        assert session.connect("c2", content_version=99)[1] == "content_version_mismatch"

    def test_duplicate_connection_rejected(self):
        session = _full_session(1)
        assert session.connect("client_0") == (False, "already_connected")


class TestPartyCapAndLockIn:
    def test_party_cap_is_six_players_total(self):
        session = _full_session(MAX_PLAYERS - 1)
        assert session.player_count == MAX_PLAYERS
        ok, reason = session.connect("overflow_client")
        assert ok is False
        assert reason == "party_full"

    def test_mission_cannot_start_until_all_locked_in(self):
        session = _full_session(2)
        ok, reason = session.start_mission("contract_0")
        assert ok is False
        assert reason == "not_all_locked_in"

        assert session.lock_in("host") is True
        ok, reason = session.start_mission("contract_0")
        assert ok is False

        assert session.lock_in("client_1") is True
        assert session.all_locked_in() is False
        assert session.lock_in("client_0") is True
        assert session.all_locked_in() is True
        ok, reason = session.start_mission("contract_0")
        assert ok is True
        assert reason == "mission_started"
        assert session.state == SessionState.MISSION

    def test_only_host_can_start_mission(self):
        session = _full_session(1)
        session.lock_in("host")
        session.lock_in("client_0")
        ok, reason = session.start_mission("contract_0", by_player_id="client_0")
        assert ok is False
        assert reason == "not_host"

    def test_unlock_allowed_only_in_lobby(self):
        session = _full_session(1)
        assert session.lock_in("host") is True
        assert session.unlock("host") is True
        session.lock_in("host")
        session.lock_in("client_0")
        assert session.start_mission("contract_0")[0] is True
        assert session.lock_in("host") is False

    def test_start_mission_invalid_after_start(self):
        session = _full_session(1)
        session.lock_in("host")
        session.lock_in("client_0")
        session.start_mission("contract_0")
        assert session.start_mission("contract_1") == (False, "invalid_state")


class TestLateJoinAndHostLoss:
    def test_late_join_rejected_after_mission_start(self):
        session = _full_session(1)
        session.lock_in("host")
        session.lock_in("client_0")
        assert session.start_mission("contract_0")[0] is True
        ok, reason = session.connect("late_client")
        assert ok is False
        assert reason == "late_join_rejected"

    def test_host_disconnect_ends_session(self):
        session = _full_session(2)
        for player in ("host", "client_0", "client_1"):
            session.lock_in(player)
        session.start_mission("contract_0")
        assert session.disconnect("host") == "session_ended"
        assert session.state == SessionState.ENDED
        assert session.end_reason == "host_disconnected"
        assert session.is_ended is True

    def test_client_disconnect_during_mission_freezes_merc(self):
        session = _full_session(1)
        session.lock_in("host")
        session.lock_in("client_0")
        session.start_mission("contract_0")
        assert session.disconnect("client_0") == "merc_frozen"
        assert session.state == SessionState.MISSION

    def test_client_disconnect_in_lobby_and_unknown_player(self):
        session = _full_session(1)
        assert session.disconnect("client_0") == "disconnected"
        assert session.disconnect("ghost") == "unknown_player"

    def test_complete_mission_ends_session(self):
        session = _full_session(1)
        session.lock_in("host")
        session.lock_in("client_0")
        session.start_mission("contract_0")
        assert session.complete_mission() is True
        assert session.state == SessionState.ENDED
        assert session.end_reason == "mission_complete"

    def test_session_guard_checks_for_unknown_or_wrong_state(self):
        session = _full_session(1)
        assert session.lock_in("ghost") is False
        assert session.unlock("ghost") is False
        assert session.complete_mission() is False  # not in mission
        assert session.unlock("client_0") is True
        session.disconnect("client_0")
        assert session.lock_in("client_0") is False
        assert session.unlock("client_0") is False
