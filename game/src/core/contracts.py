"""Core contracts module — offerings, lock-in and deployment lifecycle."""

from __future__ import annotations

import random
from dataclasses import dataclass
from enum import Enum
from typing import Dict, Iterable, List, Optional, Sequence

from core.roster import PlayerRoster

HARD_CONTRACT_CHANCE = 0.40
MIN_OFFERING_OPTIONS = 2
MAX_OFFERING_OPTIONS = 3
MAX_REWARD_BONUS = 0.50
ACTIVE_ERA = "ww1"
DEFAULT_PLAYER_SIDE = "british_commonwealth"
PLAYER_SIDES = ("british_commonwealth", "german_empire")


class ContractState(str, Enum):
    OFFERED = "offered"
    LOCKING = "locking"
    DEPLOYED = "deployed"
    COMPLETED = "completed"
    ABORTED = "aborted"


@dataclass
class ContractOption:
    """A generated contract option with hidden difficulty/reward."""

    id: str
    era: str = ACTIVE_ERA
    is_hard: bool = False
    reward_multiplier: float = 1.0
    difficulty_hidden: bool = True
    reward_hidden: bool = True
    mission_id: Optional[str] = None
    player_side: str = DEFAULT_PLAYER_SIDE

    def reveal(self) -> Dict[str, object]:
        """Reveal hidden difficulty and reward once selected."""
        self.difficulty_hidden = False
        self.reward_hidden = False
        return {
            "id": self.id,
            "era": self.era,
            "is_hard": self.is_hard,
            "reward_multiplier": self.reward_multiplier,
            "mission_id": self.mission_id,
            "player_side": self.player_side,
        }


def _unique_mission_ids(mission_ids: Optional[Iterable[str]]) -> List[str]:
    if mission_ids is None:
        return []
    pool: List[str] = []
    for raw in mission_ids:
        mission_id = str(raw)
        if mission_id and mission_id not in pool:
            pool.append(mission_id)
    return pool


def reward_multiplier_for_level(player_level: int) -> float:
    """Rewards scale +10% per level above 1, capped at +50%."""
    level = max(1, int(player_level))
    return 1.0 + min(MAX_REWARD_BONUS, (level - 1) * 0.10)


def _unique_sides(sides: Optional[Sequence[str]]) -> List[str]:
    if sides is None:
        return list(PLAYER_SIDES)
    pool: List[str] = []
    for raw in sides:
        side = str(raw)
        if side in PLAYER_SIDES and side not in pool:
            pool.append(side)
    return pool


def generate_offering(player_level: int = 1, rng: Optional[random.Random] = None,
                      era: str = ACTIVE_ERA,
                      count: Optional[int] = None,
                      mission_ids: Optional[Sequence[str]] = None,
                      player_sides: Optional[Sequence[str]] = None) -> List[ContractOption]:
    """Generate 2-3 distinct contract options with hidden difficulty/reward.

    When mission_ids are supplied (e.g. the era's mission records from
    game/data/missions.json), each option carries a mission_id and the offering
    binds distinct missions whenever enough distinct records exist. WW1
    offerings also carry a selectable player_side and mix both sides when
    multiple options are offered.
    """
    r = rng if rng is not None else random.Random()
    n = count if count is not None else r.randint(MIN_OFFERING_OPTIONS, MAX_OFFERING_OPTIONS)
    n = max(MIN_OFFERING_OPTIONS, min(MAX_OFFERING_OPTIONS, n))
    multiplier = reward_multiplier_for_level(player_level)
    pool = _unique_mission_ids(mission_ids)
    if len(pool) >= MIN_OFFERING_OPTIONS:
        n = min(n, len(pool))
    if pool:
        r.shuffle(pool)
    side_pool = _unique_sides(player_sides) if era == ACTIVE_ERA else [DEFAULT_PLAYER_SIDE]
    if not side_pool:
        side_pool = [DEFAULT_PLAYER_SIDE]
    if era == ACTIVE_ERA and len(side_pool) > 1:
        r.shuffle(side_pool)
    options: List[ContractOption] = []
    used_ids: set[str] = set()
    for i in range(n):
        is_hard = r.random() < HARD_CONTRACT_CHANCE
        mission_id = pool[i % len(pool)] if pool else None
        if mission_id is not None:
            option_id = mission_id if mission_id not in used_ids else f"{mission_id}_{i + 1}"
        else:
            option_id = f"contract_{i}"
        used_ids.add(option_id)
        player_side = side_pool[i % len(side_pool)]
        options.append(
            ContractOption(
                id=option_id,
                era=era,
                is_hard=is_hard,
                reward_multiplier=multiplier,
                mission_id=mission_id,
                player_side=player_side,
            )
        )
    return options


class DeploymentManager:
    """Host-authoritative contract selection and deployment state machine."""

    def __init__(self, player_level: int = 1):
        self.player_level = player_level
        self.state = ContractState.OFFERED
        self.selected: Optional[ContractOption] = None
        self.all_players_locked = False

    def set_all_players_locked(self, locked: bool) -> None:
        self.all_players_locked = bool(locked)

    def select_contract(self, option: ContractOption, roster: PlayerRoster) -> bool:
        """Select an offered contract and enter LOCKING (idempotent)."""
        if option is None:
            return False
        if option.player_side not in ("", *PLAYER_SIDES):
            return False
        if len(roster.mercs) == 0:
            return False
        if self.state not in (ContractState.OFFERED, ContractState.LOCKING):
            return False
        self.selected = option
        self.state = ContractState.LOCKING
        return True

    def lock_in(self, contract_id: str, roster: PlayerRoster) -> bool:
        """Lock in a chosen contract for a player. Idempotent for same id."""
        if self.selected is None or self.selected.id != contract_id:
            return False
        if len(roster.mercs) == 0:
            return False
        self.state = ContractState.LOCKING
        return True

    def start_deployment(self, contract_id: str, roster: PlayerRoster) -> bool:
        """Start deployment only after all players locked in."""
        if self.selected is None or self.selected.id != contract_id:
            return False
        if not self.all_players_locked:
            return False
        if len(roster.mercs) == 0:
            return False
        if self.state != ContractState.LOCKING:
            return False
        self.state = ContractState.DEPLOYED
        return True

    def finalize_rewards(self, success: bool) -> Dict[str, object]:
        """Apply rewards on completion; failed deployments give no reward."""
        if self.state != ContractState.DEPLOYED:
            return {"applied": False, "reason": "not_deployed"}
        self.state = ContractState.COMPLETED if success else ContractState.ABORTED
        if not success:
            return {"applied": True, "success": False, "multiplier": 0.0}
        multiplier = (
            self.selected.reward_multiplier
            if self.selected is not None
            else reward_multiplier_for_level(self.player_level)
        )
        return {"applied": True, "success": True, "multiplier": multiplier}

    def abort_unresolved(self) -> bool:
        """Restore pre-deployment state (no rewards) per ADR-0005 default."""
        self.state = ContractState.ABORTED
        return True
