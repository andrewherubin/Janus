"""Core missions module — sequential objectives and extraction rules."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Iterable, List, Set

from core.roster import Mercenary

MIN_OBJECTIVES = 4
MAX_OBJECTIVES = 8
LEGACY_FALLBACK_OBJECTIVES = 2
SUPPORTED_OBJECTIVE_KINDS = (
    "capture",
    "secure",
    "clear",
    "destroy",
    "recon",
    "retrieve",
    "defend",
    "eliminate",
    "extract",
)


@dataclass
class Objective:
    id: str
    kind: str = "capture"
    description: str = ""
    completed_mercs: Set[str] = field(default_factory=set)
    optional: bool = False

    @property
    def completed(self) -> bool:
        return bool(self.completed_mercs)


def default_objectives(contract_id: str) -> List[Objective]:
    """Legacy two-objective capture + extraction fallback for contract-only data."""
    return [
        Objective(id=f"{contract_id}_obj_1", kind="capture", description="Seize the objective"),
        Objective(id=f"{contract_id}_obj_2", kind="extract", description="Reach extraction"),
    ]


def get_objectives(contract_id: str) -> List[Objective]:
    return default_objectives(contract_id)


def objectives_for_mission(contract_id: str, mission_def: dict | None = None) -> List[Objective]:
    """Build ordered objectives from a mission record with legacy fallback."""
    if not mission_def:
        return default_objectives(contract_id)
    template = mission_def.get("objective_template") or []
    if not template:
        return default_objectives(contract_id)
    descriptions = mission_def.get("objective_descriptions") or []
    raw_objectives = mission_def.get("objectives") or []
    optional_indices_raw = mission_def.get("optional_objective_indices") or []
    optional_indices = {
        int(index)
        for index in optional_indices_raw
        if isinstance(index, int) and not isinstance(index, bool)
    }
    result: List[Objective] = []
    for index, kind in enumerate(template):
        raw = raw_objectives[index] if index < len(raw_objectives) and isinstance(raw_objectives[index], dict) else {}
        description = str(raw.get("description", ""))
        if not description and index < len(descriptions):
            description = str(descriptions[index])
        if not description:
            description = f"Objective {index + 1}"
        optional = bool(raw.get("optional", False)) or index in optional_indices
        result.append(
            Objective(
                id=f"{contract_id}_obj_{index + 1}",
                kind=str(kind),
                description=description,
                optional=optional,
            )
        )
    return result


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
        """Mark objective complete for a merc; required objectives stay ordered.

        Optional side objectives may be completed at any point once the mission
        has started and never block later required objectives or extraction.
        """
        if not self.started:
            return False
        for index, obj in enumerate(self.objectives):
            if obj.id != objective_id:
                continue
            if not obj.optional:
                for previous in self.objectives[:index]:
                    if previous.optional:
                        continue
                    if merc_uuid not in previous.completed_mercs:
                        return False
            obj.completed_mercs.add(merc_uuid)
            return True
        return False

    def merc_completed_all(self, merc_uuid: str) -> bool:
        if not self.objectives:
            return False
        return all(merc_uuid in obj.completed_mercs for obj in self.objectives)

    def merc_completed_required(self, merc_uuid: str) -> bool:
        if not self.objectives:
            return False
        return all(merc_uuid in obj.completed_mercs for obj in self.objectives if not obj.optional)

    def attempt_extraction(self, merc_uuid: str) -> bool:
        """Extraction succeeds once every required objective is completed."""
        if not self.started or not self.objectives:
            return False
        return self.merc_completed_required(merc_uuid)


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
