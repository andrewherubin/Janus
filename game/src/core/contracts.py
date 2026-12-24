"""Core contracts module — offerings, lock-in and deployment lifecycle."""

from __future__ import annotations

import random
from dataclasses import dataclass, field
from enum import Enum
from typing import Dict, List, Optional

from core.roster import PlayerRoster

HARD_CONTRACT_CHANCE = 0.40
MIN_OFFERING_OPTIONS = 2
MAX_OFFERING_OPTIONS = 3
MAX_REWARD_BONUS = 0.50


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
    era: str = "wwii"
    is_hard: bool = False
    reward_multiplier: float = 1.0
    difficulty_hidden: bool = True
    reward_hidden: bool = True

    def reveal(self) -> Dict[str, object]:
        """Reveal hidden difficulty and reward once selected."""
        self.difficulty_hidden = False
        self.reward_hidden = False
        return {
            "id": self.id,
            "era": self.era,
            "is_hard": self.is_hard,
            "reward_multiplier": self.reward_multiplier,
        }


def reward_multiplier_for_level(player_level: int) -> float:
    """Rewards scale +10% per level above 1, capped at +50%."""
    level = max(1, int(player_level))
    return 1.0 + min(MAX_REWARD_BONUS, (level - 1) * 0.10)


def generate_offering(player_level: int = 1, rng: Optional[random.Random] = None,
                      era: str = "wwii",
                      count: Optional[int] = None) -> List[ContractOption]:
    """Generate 2-3 distinct contract options with hidden difficulty/reward."""
    r = rng if rng is not None else random.Random()
    n = count if count is not None else r.randint(MIN_OFFERING_OPTIONS, MAX_OFFERING_OPTIONS)
    n = max(MIN_OFFERING_OPTIONS, min(MAX_OFFERING_OPTIONS, n))
    multiplier = reward_multiplier_for_level(player_level)
    options: List[ContractOption] = []
    for i in range(n):
        is_hard = r.random() < HARD_CONTRACT_CHANCE
        options.append(
            ContractOption(
                id=f"contract_{i}",
                era=era,
                is_hard=is_hard,
                reward_multiplier=multiplier,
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
        if not roster.can_recruit() and len(roster.mercs) == 0:
            # A full roster is valid; only an empty roster with no mercs cannot deploy.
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
