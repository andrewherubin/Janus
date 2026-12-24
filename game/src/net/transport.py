"""Core multiplayer transport rules — host-authoritative session model.

Pure Python model of the host-authoritative lobby/session rules used by the
multiplayer test harness. It has no engine or network dependencies; the
Godot/ENet transport can drive this state machine once implemented.
"""

from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
from typing import Dict, List, Optional, Tuple

PROTOCOL_VERSION = 1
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


class GameSession:
    """Host-authoritative party session.

    Rules enforced here:
      - protocol/app/content version handshake
      - max 6 players (host + up to 5 clients)
      - armory lock-in required before mission start
      - late joins rejected once the mission starts
      - host disconnect ends the session (ADR default)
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
    def start_mission(self, contract_id: str, by_player_id: Optional[str] = None) -> Tuple[bool, str]:
        """Host starts the mission; requires all connected players locked in."""
        if by_player_id is not None and by_player_id != self.host_id:
            return False, "not_host"
        if self.state != SessionState.LOBBY:
            return False, "invalid_state"
        if not self.all_locked_in():
            return False, "not_all_locked_in"
        self.contract_id = contract_id
        self.state = SessionState.MISSION
        return True, "mission_started"

    def complete_mission(self) -> bool:
        if self.state != SessionState.MISSION:
            return False
        self.state = SessionState.ENDED
        self.end_reason = "mission_complete"
        return True
