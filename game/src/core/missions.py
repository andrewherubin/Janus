"""Core missions module — sequential objectives and extraction rules."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Iterable, List, Set

from core.roster import Mercenary

MIN_OBJECTIVES = 2
MAX_OBJECTIVES = 3


@dataclass
class Objective:
    id: str
    kind: str = "capture"
    description: str = ""
    completed_mercs: Set[str] = field(default_factory=set)

    @property
    def completed(self) -> bool:
        return bool(self.completed_mercs)


def default_objectives(contract_id: str) -> List[Objective]:
    """Deterministic 2-3 objective template for a contract."""
    return [
        Objective(id=f"{contract_id}_obj_1", kind="capture", description="Capture the objective"),
        Objective(id=f"{contract_id}_obj_2", kind="eliminate", description="Eliminate enemy leaders"),
        Objective(id=f"{contract_id}_obj_3", kind="extract", description="Reach extraction"),
    ]


def get_objectives(contract_id: str) -> List[Objective]:
    return default_objectives(contract_id)


class MissionManager:
    """Tracks sequential objective completion and per-merc extraction."""

    def __init__(self, contract_id: str, objectives: Iterable[Objective] | None = None):
        self.contract_id = contract_id
        self.objectives: List[Objective] = (
            list(objectives) if objectives is not None else default_objectives(contract_id)
        )
        self.started = False

    def get_objectives(self) -> List[Objective]:
        return self.objectives

    def start_objective_sequence(self) -> bool:
        if not self.objectives:
            return False
        self.started = True
        return True

    def complete_objective(self, objective_id: str, merc_uuid: str) -> bool:
        """Mark objective complete for a merc; requires previous objectives done."""
        if not self.started:
            return False
        for index, obj in enumerate(self.objectives):
            if obj.id != objective_id:
                continue
            if index > 0 and merc_uuid not in self.objectives[index - 1].completed_mercs:
                return False
            obj.completed_mercs.add(merc_uuid)
            return True
        return False

    def merc_completed_all(self, merc_uuid: str) -> bool:
        if not self.objectives:
            return False
        return all(merc_uuid in obj.completed_mercs for obj in self.objectives)

    def attempt_extraction(self, merc_uuid: str) -> bool:
        """Extraction succeeds only when the merc completed every objective in order."""
        if not self.started or not self.objectives:
            return False
        return self.merc_completed_all(merc_uuid)


def determine_end_state(mercenaries: Iterable[Mercenary]) -> str:
    """Return ``completed``, ``all_dead`` or ``partial`` for a party outcome."""
    mercs = list(mercenaries)
    if not mercs:
        return "all_dead"
    extracted = sum(1 for m in mercs if m.state == "extracted")
    dead = sum(1 for m in mercs if m.state == "dead")
    if extracted == len(mercs):
        return "completed"
    if dead == len(mercs):
        return "all_dead"
    return "partial"


def handle_unresolved_contract() -> str:
    """ABORTED policy: restore pre-deployment state, no rewards."""
    return "aborted"
