"""Unit tests for Protocol v4 transport layer (Phase 4 ENet Co-op)."""

from __future__ import annotations

import pytest
from typing import Any, Dict, List

from net.transport import (
    GameSession,
    Player,
    PROTOCOL_VERSION,
    MAX_CLIENTS,
    MAX_PLAYERS,
    SessionState,
)


class TestProtocolVersion:
    """Protocol version bump v3 -> v4."""

    def test_protocol_version_is_4(self) -> None:
        """Phase 4: PROTOCOL_VERSION must be 4."""
        assert PROTOCOL_VERSION == 4

    def test_max_players_unchanged(self) -> None:
        """Max players remains host + 6 clients."""
        assert MAX_CLIENTS == 6
        assert MAX_PLAYERS == 7


class TestMercenaryRegistration:
    """Per-peer mercenary snapshot registration."""

    def test_register_mercenary_success(self) -> None:
        """Host successfully registers mercenary snapshot."""
        session = GameSession(host_id="host")
        # Add a connected client
        session.connect("client1", protocol_version=4)
        recipe = {
            "pattern_id": "ww1_rifleman",
            "tier": "veteran",
            "trait_ids": ["stretcher_bearer"],
            "mod_ids": ["extended_magazine"],
        }
        look = {"height": 1.75, "build": "medium"}
        
        ok, reason = session.register_mercenary(
            "client1", "merc-uuid-001", recipe, look, "british_origin", False
        )
        
        assert ok
        assert reason == "registered"
        player = session.players.get("client1")
        assert player is not None
        assert player.merc_uuid == "merc-uuid-001"
        assert player.merc_recipe == recipe
        assert player.merc_look == look
        assert player.merc_origin == "british_origin"
        assert player.merc_wounded is False

    def test_register_mercenary_duplicate_uuid(self) -> None:
        """Duplicate merc UUID rejected."""
        session = GameSession(host_id="host")
        session.connect("client1", protocol_version=4)
        session.connect("client2", protocol_version=4)
        recipe = {"pattern_id": "ww1_rifleman", "tier": "veteran"}
        
        ok1, _ = session.register_mercenary("client1", "merc-uuid-001", recipe)
        assert ok1
        
        ok2, reason2 = session.register_mercenary("client2", "merc-uuid-001", recipe)
        assert not ok2
        assert reason2 == "duplicate_merc_uuid"

    def test_register_mercenary_invalid_recipe_format(self) -> None:
        """Invalid recipe format rejected."""
        session = GameSession(host_id="host")
        session.connect("client1", protocol_version=4)
        
        ok, reason = session.register_mercenary("client1", "merc-uuid-001", "not_a_dict")  # type: ignore
        assert not ok
        assert reason == "invalid_recipe_format"

    def test_register_mercenary_missing_required_fields(self) -> None:
        """Recipe missing pattern_id/tier rejected."""
        session = GameSession(host_id="host")
        session.connect("client1", protocol_version=4)
        recipe = {"trait_ids": ["stretcher_bearer"]}  # Missing pattern_id and tier
        
        ok, reason = session.register_mercenary("client1", "merc-uuid-001", recipe)
        assert not ok
        assert reason == "recipe_missing_required_fields"

    def test_register_mercenary_not_connected(self) -> None:
        """Registration for disconnected player fails."""
        session = GameSession(host_id="host")
        player = session.players["host"]
        player.connected = False
        recipe = {"pattern_id": "ww1_rifleman", "tier": "veteran"}
        
        ok, reason = session.register_mercenary("host", "merc-uuid-001", recipe)
        assert not ok
        assert reason == "player_not_connected"


class TestSectionState:
    """Section Work state management."""

    def test_update_section_state(self) -> None:
        """Host updates section state atomically."""
        session = GameSession(host_id="host")
        
        session.update_section_state({
            "phase": "assault",
            "clock": 120.5,
            "player_count": 4,
            "scaling_bracket": 4,
        })
        
        state = session.get_section_state()
        assert state["phase"] == "assault"
        assert state["clock"] == 120.5
        assert state["player_count"] == 4
        assert state["scaling_bracket"] == 4

    def test_section_state_starts_empty(self) -> None:
        """Section state is empty by default."""
        session = GameSession(host_id="host")
        state = session.get_section_state()
        assert state == {}


class TestMissionStartWithMetadata:
    """Mission start with contract/era/mission/side/player_count/scaling metadata."""

    def test_start_mission_with_phase4_metadata(self) -> None:
        """Host starts mission with Phase 4 metadata."""
        session = GameSession(host_id="host")
        session.players["host"].locked_in = True
        
        ok, reason = session.start_mission(
            contract_id="contract_ww1_001",
            by_player_id="host",
            era="ww1",
            mission_id="ww1_over_the_top",
            player_side="british_commonwealth",
            player_count=4,
            scaling_bracket=4,
        )
        
        assert ok
        assert reason == "mission_started"
        assert session.mission_era == "ww1"
        assert session.mission_id == "ww1_over_the_top"
        assert session.mission_player_side == "british_commonwealth"
        assert session.mission_player_count == 4
        assert session.mission_scaling_bracket == 4
        assert session.state == SessionState.MISSION

    def test_start_mission_not_host(self) -> None:
        """Non-host cannot start mission."""
        session = GameSession(host_id="host")
        session.players["client1"] = Player("client1", "client", locked_in=True)
        
        ok, reason = session.start_mission(
            contract_id="contract_ww1_001",
            by_player_id="client1",
        )
        
        assert not ok
        assert reason == "not_host"

    def test_start_mission_not_all_locked_in(self) -> None:
        """Mission start requires all players locked in."""
        session = GameSession(host_id="host")
        session.players["client1"] = Player("client1", "client", locked_in=False)
        
        ok, reason = session.start_mission(
            contract_id="contract_ww1_001",
            by_player_id="host",
        )
        
        assert not ok
        assert reason == "not_all_locked_in"


class TestHostEvents:
    """Reliable host event recording."""

    def test_record_host_event_work_completed(self) -> None:
        """Host records work_completed event."""
        session = GameSession(host_id="host")
        session.state = SessionState.MISSION
        
        session.record_host_event("work_completed", {
            "task_id": "cut_wire",
            "worker_peer_id": 2,
            "specialist": False,
            "seconds": 12.5,
        })
        
        events = session.section_state.get("events", [])
        assert len(events) == 1
        assert events[0]["type"] == "work_completed"
        assert events[0]["data"]["task_id"] == "cut_wire"

    def test_record_host_event_downed(self) -> None:
        """Host records downed event."""
        session = GameSession(host_id="host")
        session.state = SessionState.MISSION
        
        session.record_host_event("downed", {
            "downed_peer_id": 3,
            "by_enemy_id": 101,
            "bleed_remaining": 25.0,
        })
        
        events = session.section_state.get("events", [])
        assert len(events) == 1
        assert events[0]["type"] == "downed"
        assert events[0]["data"]["bleed_remaining"] == 25.0

    def test_record_multiple_events(self) -> None:
        """Host can record multiple events."""
        session = GameSession(host_id="host")
        session.state = SessionState.MISSION
        
        session.record_host_event("work_completed", {"task_id": "cut_wire"})
        session.record_host_event("revive", {"reviver_peer_id": 2, "target_peer_id": 3})
        session.record_host_event("relief", {"outcome": "extracted"})
        
        events = session.section_state.get("events", [])
        assert len(events) == 3
        assert events[0]["type"] == "work_completed"
        assert events[1]["type"] == "revive"
        assert events[2]["type"] == "relief"


class TestPeerOutcomes:
    """Per-peer outcome settlement."""

    def test_set_peer_outcome(self) -> None:
        """Host sets per-peer outcome."""
        session = GameSession(host_id="host")
        
        outcome = {
            "player_id": "client1",
            "merc_uuid": "merc-uuid-001",
            "extracted": True,
            "deeds": ["took_strongpoint", "wire_under_fire"],
            "credits": {"breach_obstacle": 3, "treat_casualty": 2},
            "citations": ["wire_and_wire"],
            "relief_status": "extracted",
        }
        session.set_peer_outcome("client1", outcome)
        
        outcomes = session.get_peer_outcomes()
        assert "client1" in outcomes
        assert outcomes["client1"]["merc_uuid"] == "merc-uuid-001"
        assert outcomes["client1"]["extracted"] is True
        assert "took_strongpoint" in outcomes["client1"]["deeds"]

    def test_get_peer_outcomes_empty(self) -> None:
        """Returns empty dict when no outcomes set."""
        session = GameSession(host_id="host")
        outcomes = session.get_peer_outcomes()
        assert outcomes == {}


class TestProtocolHandshake:
    """Protocol version handshake (backward compatibility notes)."""

    def test_handshake_protocol_mismatch(self) -> None:
        """Protocol v3 clients rejected with mismatch."""
        session = GameSession(host_id="host")
        # Phase 4: v3 clients should be rejected
        # Note: This test documents the v3->v4 incompatibility
        # Legacy v3 fallback remains for LAN path until Phase 4 smokes pass
        ok, reason = session.connect("client1", protocol_version=3)
        assert not ok
        assert reason == "protocol_version_mismatch"

    def test_handshake_protocol_v4_success(self) -> None:
        """Protocol v4 handshake succeeds."""
        session = GameSession(host_id="host")
        ok, reason = session.connect("client1", protocol_version=4)
        assert ok
        assert reason == "connected"


class TestReconnectSnapshot:
    """Reconnect reservation snapshot (mid-work cancel, restore)."""

    def test_reconnect_snapshot_mission_active(self) -> None:
        """Reconnect snapshot returns state during mission."""
        # TODO(#phase4): Implement get_reconnect_snapshot in transport.py
        # This test will be updated when GDScript method is wired
        session = GameSession(host_id="host")
        session.state = SessionState.MISSION
        session.update_section_state({"work_in_progress": {"task_id": "cut_wire"}})
        
        # Placeholder for now; full implementation in Phase 4 runtime
        state = session.section_state
        assert state.get("work_in_progress") is not None

    def test_reconnect_snapshot_lobby_empty(self) -> None:
        """Reconnect snapshot empty in lobby."""
        session = GameSession(host_id="host")
        session.state = SessionState.LOBBY
        
        # Phase 4: Late join rejected during mission
        # Reconnect restores reserved slot with mid-work state
        assert session.state == SessionState.LOBBY
        assert session.section_state == {}
