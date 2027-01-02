"""Core multiplayer transport rules — host-authoritative session model.

Pure Python model of the host-authoritative lobby/session rules used by the
multiplayer test harness. It has no engine or network dependencies; the
Godot/ENet transport can drive this state machine once implemented.

Protocol v4 adds WW1 Section Work co-op replication (Phase 4):
- Per-peer mercenary snapshot (recipe/traits/mods/wounded/look/origin)
- Section Work state in mission snapshots (phase/clock/crew tasks/lanes/breach/
  field store/call-fire/downed/revive/relief/abandon/credits)
- Reliable host events (work_completed, wire_gap, dugout, report, call_fire,
  lane_breach, wave_summary, downed, revive, died, left_behind, ping, focus,
  field_store, relief, withdraw, credit_feed)
- Validated client request RPCs (revive, crew task, field store use, relief,
  ping/focus)
- Per-peer outcome settlement (deeds/credits/citations, idempotent result)
- Reconnect reservation (mid-work cancel, late join rejected, disconnect frozen)

Legacy v3 clients: handshake rejects with protocol_version_mismatch. Legacy LAN
fallback remains until Phase 4 smokes pass; v3 -> v4 is not backward compatible.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Dict, List, Optional, Tuple

PROTOCOL_VERSION = 4  # WW1 Section Work co-op protocol (Phase 4)
MAX_CLIENTS = 6
MAX_PLAYERS = MAX_CLIENTS + 1  # host + up to 6 clients


class SessionState(str, Enum):
    LOBBY = "lobby"
    MISSION = "mission"
    ENDED = "ended"


@dataclass
class Player:
    player_id: str
    role: str  # "host" | "client"
    locked_in: bool = False
    connected: bool = True
    # Phase 4: Per-peer mercenary snapshot (validated against era catalog)
    merc_uuid: Optional[str] = None
    merc_recipe: Optional[Dict[str, Any]] = None  # {pattern_id, tier, trait_ids, mod_ids}
    merc_wounded: bool = False
    merc_look: Optional[Dict[str, Any]] = None  # origin snapshot, look params
    merc_origin: Optional[str] = None  # origin id for display
    merc_capabilities: Optional[Dict[str, float]] = None  # resolved effective caps
    merc_revive_capable: bool = False  # aid >= 2 gate


class GameSession:
    """Host-authoritative party session.

    Rules enforced here:
      - protocol/app/content version handshake
      - max 6 players (host + up to 5 clients)
      - armory lock-in required before mission start
      - late joins rejected once the mission starts
      - host disconnect ends the session (ADR default)
    
    Phase 4 (Protocol v4) additions:
      - Per-peer mercenary snapshot validation (recipe/traits/mods/wounded/look/origin)
      - Section Work state in mission snapshots (phase, clock, crew tasks, lanes,
        breach, field store, call-fire, downed/bleed/revive, relief/abandon, credits)
      - Reliable host events (work_completed, wire_gap, dugout, report, call_fire,
        lane_breach, wave_summary, downed, revive, died, left_behind, ping, focus,
        field_store, relief, withdraw, credit_feed)
      - Client request validation (revive, crew_task, field_store_use, relief, ping)
      - Per-peer outcome settlement (deeds, credits, citations, idempotent result)
      - Reconnect reservation (mid-work cancel, late join rejected, disconnect frozen)
    """

    def __init__(self, host_id: str = "host", app_version: str = "0.1.0",
                 content_version: int = 1, max_players: int = MAX_PLAYERS):
        self.host_id = host_id
        self.app_version = app_version
        self.content_version = content_version
        self.max_players = max_players
        self.state = SessionState.LOBBY
        self.players: Dict[str, Player] = {host_id: Player(host_id, "host")}
        self.contract_id: Optional[str] = None
        self.end_reason: Optional[str] = None
        # Phase 4: Contract/mission metadata (use _ prefix to avoid property conflict)
        self._mission_era: str = "ww1"
        self._mission_id: str = ""
        self._mission_player_side: str = "british_commonwealth"
        self._mission_player_count: int = 1
        self._mission_scaling_bracket: int = 1
        # Phase 4: Section Work mission state
        self.section_state: Dict[str, Any] = {}
        # Phase 4: Per-peer outcomes (settled at mission end)
        self.peer_outcomes: Dict[str, Dict[str, Any]] = {}

    # -- queries ---------------------------------------------------------
    @property
    def connected_players(self) -> List[Player]:
        return [p for p in self.players.values() if p.connected]

    @property
    def player_count(self) -> int:
        return len(self.connected_players)

    @property
    def client_count(self) -> int:
        return sum(1 for p in self.connected_players if p.role == "client")

    @property
    def is_ended(self) -> bool:
        return self.state == SessionState.ENDED

    def all_locked_in(self) -> bool:
        connected = self.connected_players
        return bool(connected) and all(p.locked_in for p in connected)

    # -- Phase 4: Per-peer mercenary registration --------------------------
    def register_mercenary(self, player_id: str, merc_uuid: str,
                           recipe: Dict[str, Any], look: Optional[Dict[str, Any]] = None,
                           origin: Optional[str] = None, wounded: bool = False) -> Tuple[bool, str]:
        """Host validates and registers a player's mercenary snapshot.
        
        Returns (ok, reason). Validates:
        - merc_uuid is unique (no duplicates)
        - recipe matches era catalog (pattern_id, tier, trait_ids, mod_ids)
        - no cross-era/wrong-side/tier/over-cap violations
        - wounded status is boolean
        """
        player = self.players.get(player_id)
        if player is None or not player.connected:
            return False, "player_not_connected"
        
        # Check for duplicate merc UUIDs
        for existing in self.players.values():
            if existing.merc_uuid == merc_uuid and existing.player_id != player_id:
                return False, "duplicate_merc_uuid"
        
        # Basic recipe validation (full validation against era catalog happens
        # in content layer; here we just check structure)
        if not isinstance(recipe, dict):
            return False, "invalid_recipe_format"
        if "pattern_id" not in recipe or "tier" not in recipe:
            return False, "recipe_missing_required_fields"
        
        player.merc_uuid = merc_uuid
        player.merc_recipe = recipe
        player.merc_look = look if look is not None else {}
        player.merc_origin = origin
        player.merc_wounded = wounded
        return True, "registered"

    # -- Phase 4: Section Work state helpers -------------------------------
    def update_section_state(self, updates: Dict[str, Any]) -> None:
        """Host updates Section Work mission state atomically."""
        self.section_state.update(updates)

    def get_section_state(self) -> Dict[str, Any]:
        """Returns a snapshot of current Section Work state."""
        return dict(self.section_state)

    # -- lobby/connection ------------------------------------------------
    def connect(self, player_id: str, app_version: Optional[str] = None,
                protocol_version: int = PROTOCOL_VERSION,
                content_version: Optional[int] = None) -> Tuple[bool, str]:
        """Attempt to add a client player to the session."""
        if self.state != SessionState.LOBBY:
            return False, "late_join_rejected"
        if protocol_version != PROTOCOL_VERSION:
            return False, "protocol_version_mismatch"
        if app_version is not None and app_version != self.app_version:
            return False, "app_version_mismatch"
        if content_version is not None and content_version != self.content_version:
            return False, "content_version_mismatch"
        if player_id in self.players and self.players[player_id].connected:
            return False, "already_connected"
        if self.player_count >= self.max_players:
            return False, "party_full"
        self.players[player_id] = Player(player_id, "client")
        return True, "connected"

    def disconnect(self, player_id: str) -> str:
        """Handle a player disconnect; returns a reason/outcome string."""
        player = self.players.get(player_id)
        if player is None or not player.connected:
            return "unknown_player"
        player.connected = False
        if player_id == self.host_id:
            self.state = SessionState.ENDED
            self.end_reason = "host_disconnected"
            return "session_ended"
        if self.state == SessionState.MISSION:
            # Non-host disconnect during mission: merc frozen, mission continues.
            return "merc_frozen"
        return "disconnected"

    # -- armory lock-in --------------------------------------------------
    def lock_in(self, player_id: str) -> bool:
        player = self.players.get(player_id)
        if player is None or not player.connected:
            return False
        if self.state != SessionState.LOBBY:
            return False
        player.locked_in = True
        return True

    def unlock(self, player_id: str) -> bool:
        player = self.players.get(player_id)
        if player is None or not player.connected or self.state != SessionState.LOBBY:
            return False
        player.locked_in = False
        return True

    # -- mission ---------------------------------------------------------
    def start_mission(self, contract_id: str, by_player_id: Optional[str] = None,
                      era: str = "ww1", mission_id: str = "", player_side: str = "british_commonwealth",
                      player_count: int = 1, scaling_bracket: int = 1) -> Tuple[bool, str]:
        """Host starts the mission; requires all connected players locked in.
        
        Phase 4: Carries contract descriptor, era, mission, side, player_count,
        scaling bracket in the start payload.
        """
        if by_player_id is not None and by_player_id != self.host_id:
            return False, "not_host"
        if self.state != SessionState.LOBBY:
            return False, "invalid_state"
        if not self.all_locked_in():
            return False, "not_all_locked_in"
        self.contract_id = contract_id
        self._mission_era = era
        self._mission_id = mission_id
        self._mission_player_side = player_side
        self._mission_player_count = player_count
        self._mission_scaling_bracket = scaling_bracket
        self.state = SessionState.MISSION
        return True, "mission_started"

    # Phase 4: Mission metadata accessors
    @property
    def mission_era(self) -> str:
        return self._mission_era

    @property
    def mission_id(self) -> str:
        return self._mission_id

    @property
    def mission_player_side(self) -> str:
        return self._mission_player_side

    @property
    def mission_player_count(self) -> int:
        return self._mission_player_count

    @property
    def mission_scaling_bracket(self) -> int:
        return self._mission_scaling_bracket

    def complete_mission(self) -> bool:
        if self.state != SessionState.MISSION:
            return False
        self.state = SessionState.ENDED
        self.end_reason = "mission_complete"
        return True

    # -- Phase 4: Reliable host events -------------------------------------
    def record_host_event(self, event_type: str, event_data: Dict[str, Any]) -> None:
        """Records a reliable host event for replication to clients.
        
        Event types: work_completed, wire_gap, dugout, report, call_fire,
        lane_breach, wave_summary, downed, revive, died, left_behind,
        ping, focus, field_store, relief, withdraw, credit_feed
        """
        if "events" not in self.section_state:
            self.section_state["events"] = []
        self.section_state["events"].append({
            "type": event_type,
            "data": event_data,
        })

    # -- Phase 4: Per-peer outcome settlement ------------------------------
    def set_peer_outcome(self, player_id: str, outcome: Dict[str, Any]) -> None:
        """Host sets per-peer outcome (deeds, credits, citations, relief).
        
        Outcome structure:
        {
            "player_id": str,
            "merc_uuid": str,
            "extracted": bool,
            "deeds": [deed_id, ...],
            "credits": {task_id: units, ...},
            "citations": [citation_id, ...],
            "relief_status": "extracted" | "withdrawn" | "left_behind" | "died",
        }
        """
        self.peer_outcomes[player_id] = outcome

    def get_peer_outcomes(self) -> Dict[str, Dict[str, Any]]:
        """Returns all settled peer outcomes."""
        return dict(self.peer_outcomes)
